# totp

**English** | [简体中文](README.zh-CN.md)

A tiny local-only TOTP authenticator for the macOS menu bar, written in native Swift with AppKit and SwiftUI. No network requests, no telemetry, no cloud sync.

![Menu bar quick panel](docs/popover-en.png)

![Management window](docs/manage-en.png)

[Features](#features) · [Quick Start](#quick-start) · [Build](#build) · [Usage](#usage) · [CLI](#command-line) · [Security](#data--security) · [Limitations](#limitations)

## Features

- **Menu bar quick panel**: click the shield icon to open the 15 most recently used codes (configurable 5–30). Search all entries by issuer or account, and click any row to copy its code; the panel closes automatically.
- **Management window**: search, copy, rename, delete, add entries manually, and view live countdowns.
- **Flexible import**:
  - scan QR codes with the camera (QR only; frames stay on this device);
  - recognize QR codes from screenshots or PNG / JPG / HEIC images;
  - import Google Authenticator "Export accounts" QR codes (`otpauth-migration://...`), including multi-QR batches with automatic deduplication;
  - paste `otpauth://` links, migration links, or raw Base32 secrets.
- **Export**: save all entries as `otpauth://totp/...` lines in a `.txt` file, or preview/copy/save a single entry as a QR code PNG or text.
- Supports SHA1 / SHA256 / SHA512, 6/8-digit codes, and custom periods.
- Follows the system language by default; Chinese and English can be switched under `⋯` → Language in the management window.
- Codes refresh every second with remaining seconds in both the quick panel and management window; the countdown turns orange at ≤ 5 seconds.
- Data stays local in Application Support with `0600` file permissions.

## Quick Start

1. Download `totp-macos-arm64.zip` from [Releases](https://github.com/lawxen/totp-mac/releases) and unzip it.
2. Move `totp.app` to `~/Applications` (or `/Applications`) and open it. The app lives in the menu bar with no Dock icon.
3. Click the shield icon → **Manage All** → import from a QR image/camera or add entries manually.
4. Optional CLI symlink:

```bash
ln -s ~/Applications/totp.app/Contents/MacOS/totp /usr/local/bin/totp
totp code github
```

The app is ad-hoc signed. If Gatekeeper blocks a downloaded copy, right-click → Open, or run:

```bash
xattr -dr com.apple.quarantine /path/to/totp.app
```

## Build

Requirements:

- macOS 13 or later (verified on M1 Max / macOS 27.2);
- Swift 6.4 toolchain;
- works with only the Command Line Tools installed (see the SDK note below).

```bash
make app       # build dist/totp.app
make run       # build and open
make install   # install to ~/Applications
make test      # run the 47 core tests (8 suites)
open dist/totp.app
```

A fresh install starts with an empty list.

<details>
<summary>SDK note (Command Line Tools environment)</summary>

This machine has only the Xcode Command Line Tools, not full Xcode. The macOS 27 SDK's SwiftUI turns `@State` and friends into compiler macros, but the `SwiftUIMacros` plugin ships only with full Xcode and is absent from the CLT:

```
external macro implementation type 'SwiftUIMacros.StateMacro' could not be found
```

The CLT also includes `MacOSX26.5.sdk`, whose SwiftUI still uses plain property wrappers. The Makefile prefers that SDK (`--sdk /Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk`), so full Xcode is not required. If that SDK is missing, the default SDK is used; if the default is macOS 27, install full Xcode or point `SDK_26` at an available SDK.

`make test` does not need XCTest either: tests use Swift Testing, and the Makefile passes the CLT's `TestingMacros` plugin path to `swift test`.

</details>

## Release

Pushing a `v*` tag triggers `.github/workflows/release.yml`:

```bash
git tag v0.3.2
git push origin v0.3.2
```

- Builds on `macos-15` (Apple Silicon / arm64) and verifies `lipo -archs` is arm64 only.
- Publishes a single asset, `totp-macos-arm64.zip`, containing only `totp.app`.
- GitHub also adds auto-generated Source code (zip/tar.gz) links; those are platform-provided and cannot be removed.

## Usage

### Menu bar panel

- Left-click the shield icon to open the panel; the search field receives focus automatically.
- Shows 15 recently used codes by default. Adjust between 5 and 30 from the bottom "Recent · N" menu or `⋯` → "Quick panel count" in the management window; the setting is saved in UserDefaults.
- Panel height adapts to entry count and screen height; it scrolls when needed.
- Typing searches all entries by issuer and account.
- Each row shows remaining seconds on the right, sharing the once-per-second refresh with the progress bar (no extra timer).
- Clicking a row copies the current code; the panel closes after about 0.45 seconds.
- `Esc` closes the panel; `⌘O` opens the management window; right-click the icon for a context menu.

### Management window

- **Import**: paste links/secrets, scan with the camera, or import from a QR image.
- **Add**: enter issuer, account, Base32 secret, algorithm, digits, and period manually.
- **Export**: save all entries to `.txt`, one `otpauth://totp/...` link per line (issuer, account, secret, algorithm, digits, period). Exports contain plaintext secrets—keep them safe.
- Per-row actions: copy, export, edit name, delete. Export opens a single-entry panel with QR preview, PNG save, and text copy/save.
- The top search field filters in real time; entries are sorted by issuer.
- `⌘W` closes the window; `⌘Q` quits.

### Import from Google Authenticator

1. In Google Authenticator, open **Transfer codes** → **Export accounts**.
2. Select accounts and generate the QR code(s).
3. In totp, click **Import** → **Scan with Camera** and point at the QR code, or take a screenshot and use **Import from Image…**.
4. For multiple QR codes, scan/import each one.
5. Existing accounts are skipped automatically.

### Supported pasted content

One entry per line; formats can be mixed:

```
otpauth://totp/GitHub:alice?secret=JBSWY3DPEHPK3PXP&issuer=GitHub
otpauth-migration://offline?data=...
JBSW Y3DP EHPK 3PXP
```

Grouped Base32 secrets such as `JBSW Y3DP EHPK 3PXP` are supported.

### Command line

The same executable doubles as a CLI:

```bash
# Direct invocation
~/Applications/totp.app/Contents/MacOS/totp code github
~/Applications/totp.app/Contents/MacOS/totp list

# Or via symlink
ln -s ~/Applications/totp.app/Contents/MacOS/totp /usr/local/bin/totp
totp code github       # print raw digits
totp list              # name<TAB>account<TAB>code per line
totp help
```

- Queries match issuer, account, and name; `code` reports candidates when multiple entries match.
- Use `--data <entries.json>` or `TOTP_DATA_PATH` to specify a data file.
- Running `totp` with no arguments in a terminal prints help; launching from Finder / `open` starts the menu bar app. CLI mode never initializes the UI.

## Data & Security

- Data file: `~/Library/Application Support/totp/entries.json`
- Directory permissions `0700`, file permissions `0600`
- First launch on the default path copies an existing `~/Library/Application Support/Kelpfish/entries.json` to the new location (the old file is kept).
- Secrets are stored as plaintext Base32 **without** Keychain or extra encryption. Enable FileVault and avoid syncing this file to untrusted locations.
- The app makes no network requests, and exports (`.txt` / QR PNG) also contain plaintext secrets. Export files use `0600`.
- The app uses ad-hoc signing and is intended for local use only.

## Limitations

- TOTP only; HOTP entries are skipped with a notice during import.
- MD5 is not supported.
- No iCloud/multi-device sync or Touch ID unlock.
- On multi-display setups, macOS places the menu bar icon on the active display; if using Bartender / Ice, make sure totp is not hidden.

## Project Structure

```
Sources/TotpCore/      TOTP, Base32, import parsing, QR recognition, storage, localization, CLI
Sources/Totp/          AppKit menu bar / popover / management window / SwiftUI UI
Tests/TotpCoreTests/   Swift Testing unit tests
tools/icon.icns            Prebuilt app icon (single 256px image)
resources/en.lproj/        English InfoPlist.strings (camera permission text)
build/Info.plist           App bundle configuration
Makefile                   Build, package, sign, test
```

## Tests

```bash
make test
```

Covers RFC 6238 vectors (SHA1/SHA256/SHA512), Base32 encoding/decoding, `otpauth://` parse/export round trips, Google Authenticator protobuf migration, HOTP skipping, deduplication, persistence, file permissions, QR image round trips, CLI output/error handling, and localization.
