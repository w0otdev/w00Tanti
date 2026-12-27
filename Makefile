DYLIB_NAME   := W00TW34K.dylib
ANTI_NAME    := w00tanti.dylib
LAYOUT_NAME  := W00TLayout.dylib
REZA_NAME    := W00TReza.dylib
OUT_DIR      := build
OUT_DYLIB    := $(OUT_DIR)/$(DYLIB_NAME)
ANTI_DYLIB   := $(OUT_DIR)/$(ANTI_NAME)
LAYOUT_DYLIB := $(OUT_DIR)/$(LAYOUT_NAME)
REZA_DYLIB   := $(OUT_DIR)/$(REZA_NAME)
MIN_IOS      := 15.1
ARCH         := arm64

SDK_PATH     ?= $(shell xcrun --sdk iphoneos --show-sdk-path 2>/dev/null)
CLANG        ?= $(shell xcrun --sdk iphoneos --find clang 2>/dev/null || echo clang)
SWIFTC       ?= $(shell xcrun --sdk iphoneos --find swiftc)
INSTALL_NAME ?= @executable_path/Frameworks/$(DYLIB_NAME)
ANTI_INSTALL ?= @executable_path/Frameworks/$(ANTI_NAME)
LAYOUT_INST  ?= @executable_path/Frameworks/$(LAYOUT_NAME)
REZA_INST    ?= @executable_path/Frameworks/$(REZA_NAME)

CFLAGS := -arch $(ARCH) \
          -isysroot "$(SDK_PATH)" \
          -miphoneos-version-min=$(MIN_IOS) \
          -fno-objc-arc \
          -O2 -Wall -Wextra -Wno-cast-function-type \
          -fvisibility=hidden

LDFLAGS := -dynamiclib \
           -install_name "$(INSTALL_NAME)" \
           -L"$(dir $(SWIFTC))../lib/swift/iphoneos" \
           -L"$(SDK_PATH)/usr/lib/swift" \
           -framework CoreFoundation \
           -framework CoreGraphics \
           -framework ImageIO \
           -framework Foundation \
           -framework QuartzCore \
           -framework UIKit \
           -framework UniformTypeIdentifiers \
           -lobjc

ANTI_LDFLAGS := -dynamiclib \
                -install_name "$(ANTI_INSTALL)" \
                -framework CoreFoundation \
                -framework Foundation \
                -framework Security \
                -lobjc

LAYOUT_CFLAGS := -arch $(ARCH) \
                 -isysroot "$(SDK_PATH)" \
                 -miphoneos-version-min=$(MIN_IOS) \
                 -fobjc-arc -fblocks \
                 -O2 -Wall -Wextra -Wno-cast-function-type \
                 -fvisibility=hidden

LAYOUT_LDFLAGS := -dynamiclib \
                  -install_name "$(LAYOUT_INST)" \
                  -framework CoreGraphics \
                  -framework Foundation \
                  -framework QuartzCore \
                  -framework UIKit

REZA_LDFLAGS := -dynamiclib \
                -install_name "$(REZA_INST)" \
                -framework CoreGraphics \
                -framework Foundation \
                -framework QuartzCore \
                -framework UIKit \
                -lobjc

.PHONY: all clean

all: $(OUT_DYLIB) $(ANTI_DYLIB) $(LAYOUT_DYLIB) $(REZA_DYLIB)

$(OUT_DIR)/Tweak.o: Tweak.m W00TAccent.h W00TPerformance.h Makefile
	@test -n "$(SDK_PATH)" || (echo "Error: iOS SDK not found. Run on macOS with Xcode or set SDK_PATH." && exit 1)
	@mkdir -p $(OUT_DIR)
	$(CLANG) $(CFLAGS) -fblocks -c $< -o $@

$(OUT_DIR)/W00TLiquidTabs.o: W00TLiquidTabs.swift Makefile
	@test -n "$(SWIFTC)" || (echo "W00TW34K requires Xcode 26 or newer for SwiftUI Liquid Glass." && exit 1)
	@mkdir -p $(OUT_DIR)
	$(SWIFTC) -target $(ARCH)-apple-ios$(MIN_IOS) -sdk "$(SDK_PATH)" \
		-parse-as-library -module-name W00TW34K -swift-version 5 -O \
		-emit-object $< -o $@

# Let the iPhoneOS linker driver record the SDK from the sysroot separately
# from the deployment target in LC_BUILD_VERSION.
$(OUT_DYLIB): $(OUT_DIR)/Tweak.o $(OUT_DIR)/W00TLiquidTabs.o
	$(CLANG) -arch $(ARCH) -isysroot "$(SDK_PATH)" -miphoneos-version-min=$(MIN_IOS) \
		$(LDFLAGS) $^ -o $@
	@if command -v codesign >/dev/null 2>&1; then \
		codesign -f -s - $@; \
	elif command -v ldid >/dev/null 2>&1; then \
		ldid -S $@; \
	fi
	@echo "Built $@"

$(ANTI_DYLIB): w00tanti.m
	@test -n "$(SDK_PATH)" || (echo "Error: iOS SDK not found. Run on macOS with Xcode or set SDK_PATH." && exit 1)
	@mkdir -p $(OUT_DIR)
	$(CLANG) $(CFLAGS) $(ANTI_LDFLAGS) -o $@ $<
	@if command -v codesign >/dev/null 2>&1; then \
		codesign -f -s - $@; \
	elif command -v ldid >/dev/null 2>&1; then \
		ldid -S $@; \
	fi
	@echo "Built $@"

$(LAYOUT_DYLIB): W00TLayout.m W00TAccent.h
	@test -n "$(SDK_PATH)" || (echo "Error: iOS SDK not found. Run on macOS with Xcode or set SDK_PATH." && exit 1)
	@mkdir -p $(OUT_DIR)
	$(CLANG) $(LAYOUT_CFLAGS) $(LAYOUT_LDFLAGS) -o $@ $<
	@if command -v codesign >/dev/null 2>&1; then \
		codesign -f -s - $@; \
	elif command -v ldid >/dev/null 2>&1; then \
		ldid -S $@; \
	fi
	@echo "Built $@"

$(REZA_DYLIB): W00TReza.m W00TRezaConfig.h W00TRezaSettings.h
	@test -n "$(SDK_PATH)" || (echo "Error: iOS SDK not found. Run on macOS with Xcode or set SDK_PATH." && exit 1)
	@mkdir -p $(OUT_DIR)
	$(CLANG) $(LAYOUT_CFLAGS) $(REZA_LDFLAGS) -o $@ $<
	@if command -v codesign >/dev/null 2>&1; then \
		codesign -f -s - $@; \
	elif command -v ldid >/dev/null 2>&1; then \
		ldid -S $@; \
	fi
	@echo "Built $@"

clean:
	rm -rf $(OUT_DIR)
