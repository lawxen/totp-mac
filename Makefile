APP := dist/totp.app
BIN := $(APP)/Contents/MacOS/totp
ICON := tools/icon.icns

# This machine only has the Command Line Tools. The macOS 27 SDK's SwiftUI
# uses compiler macros whose plugin ships with full Xcode, not the CLT. The
# 26.5 SDK that is also installed still uses plain property wrappers, so build
# the app against it when it is available.
SDK_26 := /Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk
SWIFT_BUILD_FLAGS := $(if $(wildcard $(SDK_26)),--sdk $(SDK_26),)
# Shrink the release executable: optimize for size and let the linker drop
# unneeded code/exports before signing.
RELEASE_SIZE_FLAGS := -Xswiftc -Osize -Xswiftc -Xlinker -Xswiftc -dead_strip -Xswiftc -Xlinker -Xswiftc -no_exported_symbols

# Swift Testing needs its macro plugin when a full Xcode is not selected.
SWIFTC := $(shell xcrun --find swiftc 2>/dev/null)
TEST_PLUGIN_DIR := $(if $(SWIFTC),$(dir $(SWIFTC))../lib/swift/host/plugins/testing,)
TEST_FLAGS := $(if $(wildcard $(TEST_PLUGIN_DIR)),-Xswiftc -plugin-path -Xswiftc $(TEST_PLUGIN_DIR),)

.PHONY: all app build run install test clean

all: app

build:
	swift build -c release $(SWIFT_BUILD_FLAGS) $(RELEASE_SIZE_FLAGS)

app: build
	rm -rf $(APP)
	mkdir -p dist
	touch dist/.metadata_never_index
	mkdir -p $(APP)/Contents/MacOS $(APP)/Contents/Resources
	cp .build/release/totp $(BIN)
	strip -x $(BIN) 2>/dev/null || true
	cp build/Info.plist $(APP)/Contents/Info.plist
	cp $(ICON) $(APP)/Contents/Resources/totp.icns
	cp -R resources/*.lproj $(APP)/Contents/Resources/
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
	rm -rf .build dist
