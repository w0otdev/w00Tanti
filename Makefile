DYLIB_NAME   := W00TW34K.dylib
ANTI_NAME    := w00tanti.dylib
LAYOUT_NAME  := W00TLayout.dylib
OUT_DIR      := build
OUT_DYLIB    := $(OUT_DIR)/$(DYLIB_NAME)
ANTI_DYLIB   := $(OUT_DIR)/$(ANTI_NAME)
LAYOUT_DYLIB := $(OUT_DIR)/$(LAYOUT_NAME)
MIN_IOS      := 15.1
ARCH         := arm64

SDK_PATH     ?= $(shell xcrun --sdk iphoneos --show-sdk-path 2>/dev/null)
CLANG        ?= $(shell xcrun --sdk iphoneos --find clang 2>/dev/null || echo clang)
INSTALL_NAME ?= @executable_path/Frameworks/$(DYLIB_NAME)
ANTI_INSTALL ?= @executable_path/Frameworks/$(ANTI_NAME)
LAYOUT_INST  ?= @executable_path/Frameworks/$(LAYOUT_NAME)

CFLAGS := -arch $(ARCH) \
          -isysroot "$(SDK_PATH)" \
          -miphoneos-version-min=$(MIN_IOS) \
          -fno-objc-arc \
          -O2 -Wall -Wextra -Wno-cast-function-type \
          -fvisibility=hidden

LDFLAGS := -dynamiclib \
           -install_name "$(INSTALL_NAME)" \
           -framework CoreFoundation \
           -framework CoreGraphics \
           -framework Foundation \
           -framework QuartzCore \
           -framework UIKit \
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

.PHONY: all clean

all: $(OUT_DYLIB) $(ANTI_DYLIB) $(LAYOUT_DYLIB)

$(OUT_DYLIB): Tweak.m W00TAccent.h
	@test -n "$(SDK_PATH)" || (echo "Error: iOS SDK not found. Run on macOS with Xcode or set SDK_PATH." && exit 1)
	@mkdir -p $(OUT_DIR)
	$(CLANG) $(CFLAGS) $(LDFLAGS) -o $@ $<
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

clean:
	rm -rf $(OUT_DIR)
