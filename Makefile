APP := dist/totp.app
BIN := $(APP)/Contents/MacOS/totp
ICON := build/totp.icns

# This machine only has the Command Line Tools. The macOS 27 SDK's SwiftUI
# uses compiler macros whose plugin ships with full Xcode, not the CLT. The
# 26.5 SDK that is also installed still uses plain property wrappers, so build
# the app against it when it is available.
SDK_26 := /Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk
SWIFT_BUILD_FLAGS := $(if $(wildcard $(SDK_26)),--sdk $(SDK_26),)

# Swift Testing needs its macro plugin when a full Xcode is not selected.
SWIFTC := $(shell xcrun --find swiftc 2>/dev/null)
TEST_PLUGIN_DIR := $(if $(SWIFTC),$(dir $(SWIFTC))../lib/swift/host/plugins/testing,)
TEST_FLAGS := $(if $(wildcard $(TEST_PLUGIN_DIR)),-Xswiftc -plugin-path -Xswiftc $(TEST_PLUGIN_DIR),)

.PHONY: all app build icon run install test clean

all: app

build:
	swift build -c release $(SWIFT_BUILD_FLAGS)

icon: $(ICON)

$(ICON): tools/IconGen.swift
	rm -rf build/totp.iconset
	mkdir -p build/totp.iconset
	swift tools/IconGen.swift build/icon-1024.png
	@for size in 16 32 128 256 512; do \
		sips -z $$size $$size build/icon-1024.png --out build/totp.iconset/icon_$${size}x$${size}.png >/dev/null; \
		double=$$((size * 2)); \
		sips -z $$double $$double build/icon-1024.png --out build/totp.iconset/icon_$${size}x$${size}@2x.png >/dev/null; \
	done
	iconutil -c icns build/totp.iconset -o $(ICON)

app: build icon
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS $(APP)/Contents/Resources
	cp .build/release/totp $(BIN)
	cp build/Info.plist $(APP)/Contents/Info.plist
	cp $(ICON) $(APP)/Contents/Resources/totp.icns
	xattr -cr $(APP) 2>/dev/null || true
	codesign --force --sign - --timestamp=none $(APP)
	@echo "Built $(APP)"

run: app
	open $(APP)

install: app
	mkdir -p "$(HOME)/Applications"
	rm -rf "$(HOME)/Applications/totp.app"
	cp -R $(APP) "$(HOME)/Applications/"
	@echo "Installed to $(HOME)/Applications/totp.app"

test:
	swift test $(SWIFT_BUILD_FLAGS) $(TEST_FLAGS)

clean:
	rm -rf .build dist build/totp.iconset build/icon-1024.png build/totp.icns
