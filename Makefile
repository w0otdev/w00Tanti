DYLIB_NAME   := SilentReadLatest.dylib
OUT_DIR      := build
OUT_DYLIB    := $(OUT_DIR)/$(DYLIB_NAME)
MIN_IOS      := 15.1
ARCH         := arm64

SDK_PATH     ?= $(shell xcrun --sdk iphoneos --show-sdk-path 2>/dev/null)
CLANG        ?= $(shell xcrun --sdk iphoneos --find clang 2>/dev/null || echo clang)
INSTALL_NAME ?= @executable_path/Frameworks/$(DYLIB_NAME)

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
           -framework Security \
           -framework UIKit \
           -lobjc

.PHONY: all clean

all: $(OUT_DYLIB)

$(OUT_DYLIB): Tweak.m
	@test -n "$(SDK_PATH)" || (echo "Error: iOS SDK not found. Run on macOS with Xcode or set SDK_PATH." && exit 1)
	@mkdir -p $(OUT_DIR)
	$(CLANG) $(CFLAGS) $(LDFLAGS) -o $@ $<
	@if command -v codesign >/dev/null 2>&1; then \
		codesign -f -s - $@; \
	elif command -v ldid >/dev/null 2>&1; then \
		ldid -S $@; \
	fi
	@echo "Built $@"

clean:
	rm -rf $(OUT_DIR)
