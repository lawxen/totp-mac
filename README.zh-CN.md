# totp

[English](README.md) | **简体中文**

一个只在本机运行的 macOS 菜单栏 TOTP 验证码工具，使用 Swift + AppKit/SwiftUI 原生实现，没有网络请求、遥测或云同步。

[功能](#功能) · [快速开始](#快速开始) · [构建](#构建) · [使用](#使用) · [命令行](#命令行) · [数据与安全](#数据与安全) · [限制](#限制)

## 功能

- **菜单栏快捷面板**：点击盾牌图标打开，默认显示最近使用的 15 个验证码（可在 5–30 之间调整）。按发行方或账户搜索全部条目，点击一行复制验证码后自动收起。
- **管理窗口**：搜索、复制、编辑名称、删除、手动添加和实时倒计时。
- **多种导入方式**：
  - 使用摄像头直接扫描二维码（仅识别二维码，画面仅在本机处理）；
  - 从二维码截图或 PNG / JPG / HEIC 图片识别；
  - 导入 Google Authenticator 的「导出账号」二维码（`otpauth-migration://...`，支持多张分批二维码并自动跳过重复项）；
  - 直接粘贴 `otpauth://` 链接、迁移链接或 Base32 密钥。
- **导出**：将全部条目保存为 `.txt`，每行一个 `otpauth://totp/...`；也可对单条条目预览/复制/保存二维码 PNG 或文本。
- 支持 SHA1 / SHA256 / SHA512、6 / 8 位验证码、自定义周期。
- 界面默认跟随系统语言，可在管理窗口 `⋯` → 语言中切换中文或 English。
- 快捷面板和管理窗口每秒刷新验证码与剩余秒数；剩余 ≤ 5 秒时倒计时变橙。
- 数据只保存在本机 Application Support，文件权限 `0600`。

## 快速开始

1. 从 [Releases](https://github.com/lawxen/totp-mac/releases) 下载 `totp-macos-arm64.zip` 并解压。
2. 把 `totp.app` 移到 `~/Applications`（或 `/Applications`）并打开；应用只在菜单栏显示，没有 Dock 图标。
3. 点击盾牌图标 →「管理全部验证」→ 从二维码图片/摄像头导入，或手动添加。
4. 可选命令行软链接：

```bash
ln -s ~/Applications/totp.app/Contents/MacOS/totp /usr/local/bin/totp
totp code github
```

应用使用 ad-hoc 签名；从浏览器下载后如果被 Gatekeeper 拦截，右键「打开」或执行：

```bash
xattr -dr com.apple.quarantine /path/to/totp.app
```

## 构建

要求：

- macOS 13 或更新（已在 M1 Max / macOS 27.2 上验证）；
- Swift 6.4 工具链；
- 只有 Command Line Tools 也能构建（见下方 SDK 说明）。

```bash
make app       # 生成 dist/totp.app
make run       # 构建并打开
make install   # 安装到 ~/Applications
make test      # 运行 47 项核心测试（8 个 suite）
open dist/totp.app
```

全新安装首次打开列表为空。

<details>
<summary>SDK 说明（Command Line Tools 环境）</summary>

本机只有 Xcode Command Line Tools，没有完整 Xcode。macOS 27 SDK 的 SwiftUI 把 `@State` 等改成编译器宏，而 `SwiftUIMacros` 插件只随完整 Xcode 提供，CLT 里没有：

```
external macro implementation type 'SwiftUIMacros.StateMacro' could not be found
```

CLT 同时带有 `MacOSX26.5.sdk`，其中 SwiftUI 仍使用普通 property wrapper。Makefile 会优先使用该 SDK（`--sdk /Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk`），因此不需要完整 Xcode。如果该 SDK 不存在，会回退到默认 SDK；若默认是 macOS 27，请安装完整 Xcode 或让 `SDK_26` 指向可用 SDK。

`make test` 同样不需要 XCTest：测试使用 Swift Testing，Makefile 会把 CLT 的 `TestingMacros` 插件路径传给 `swift test`。

</details>

## 发布 Release

推送 `v*` 标签会触发 `.github/workflows/release.yml`：

```bash
git tag v0.3.2
git push origin v0.3.2
```

- 使用 `macos-15`（Apple Silicon / arm64）构建，并校验 `lipo -archs` 只有 arm64。
- 只发布一个 `totp-macos-arm64.zip`，压缩包内只有 `totp.app`。
- GitHub 仍会附带自动生成的 Source code (zip/tar.gz) 链接，这是平台行为，无法关闭。

## 使用

### 菜单栏面板

- 左键点击盾牌图标打开面板，搜索框自动获得焦点。
- 默认显示最近使用的 15 个验证码；可在底部「最近使用 · N 个」菜单或管理窗口 `⋯` →「快捷面板显示数量」中调整 5–30，设置保存在 UserDefaults。
- 面板高度按条目数和屏幕高度自适应，空间不够时可滚动。
- 输入关键字会搜索全部条目的发行方和账户。
- 每行右侧显示剩余秒数，与进度条共用每秒刷新（不额外启动 timer）。
- 点击任意一行复制验证码，面板约 0.45 秒后关闭。
- `Esc` 收起面板；`⌘O` 打开管理窗口；右键图标打开菜单。

### 管理窗口

- **导入**：粘贴链接/密钥、摄像头扫码，或从二维码图片导入。
- **添加**：手动填写发行方、账户、Base32 密钥、算法、位数、周期。
- **导出**：将全部条目保存为 `.txt`，每行一个 `otpauth://totp/...`（包含发行方、账户、密钥、算法、位数、周期）。导出文件包含明文密钥，请妥善保管。
- 每行操作：复制、导出、编辑名称、删除。导出会打开单条面板，可预览二维码、保存 PNG、复制或保存文本。
- 顶部搜索框实时过滤，列表按发行方排序。
- `⌘W` 关闭窗口，`⌘Q` 退出。

### 导入 Google Authenticator

1. 在 Google Authenticator 中打开「转移验证码」→「导出账号」。
2. 选择账号并生成二维码。
3. 在 totp 中点击「导入」→「摄像头扫码」对准二维码，或截图后使用「从图片导入…」。
4. 如果有多张二维码，逐张扫码/导入。
5. 已存在的账号会自动跳过。

### 支持粘贴的内容

每行一条，可以混合：

```
otpauth://totp/GitHub:alice?secret=JBSWY3DPEHPK3PXP&issuer=GitHub
otpauth-migration://offline?data=...
JBSW Y3DP EHPK 3PXP
```

纯 Base32 密钥也支持分组（如 `JBSW Y3DP EHPK 3PXP`）。

## 命令行

同一个可执行文件兼顾 CLI：

```bash
# 直接运行
~/Applications/totp.app/Contents/MacOS/totp code github
~/Applications/totp.app/Contents/MacOS/totp list

# 或建软链接
ln -s ~/Applications/totp.app/Contents/MacOS/totp /usr/local/bin/totp
totp code github       # 输出原始数字验证码
totp list              # 每行：名称<TAB>账户<TAB>验证码
totp help
```

- 查询匹配发行方、账户和名称；`code` 匹配多个条目时会报错并列出候选。
- 支持 `--data <entries.json>` 或环境变量 `TOTP_DATA_PATH` 指定数据文件。
- 在终端无参数运行 `totp` 会显示帮助；通过 Finder / `open` 启动仍进入菜单栏应用，CLI 模式不会初始化界面。

## 数据与安全

- 数据文件：`~/Library/Application Support/totp/entries.json`
- 目录权限 `0700`，文件权限 `0600`
- 首次以默认路径启动时，如果存在 `~/Library/Application Support/Kelpfish/entries.json` 且新文件不存在，会复制迁移（旧文件保留）。
- 密钥以 Base32 明文保存，**没有**使用 Keychain 或额外加密。请开启 FileVault，不要把文件放到不可信的同步目录。
- 应用不发起网络请求；导出的 `.txt` / 二维码 PNG 同样包含明文密钥，权限为 `0600`。
- 应用使用 ad-hoc 签名，仅用于本机使用。

## 限制

- 只支持 TOTP；导入 HOTP 条目时会跳过并提示。
- 不支持 MD5 算法。
- 不支持 iCloud/多设备同步、Touch ID 解锁。
- 多显示器时，菜单栏图标由 macOS 放在当前活动显示器；如果使用 Bartender / Ice，请确保 totp 没有被隐藏。

## 项目结构

```
Sources/TotpCore/      TOTP、Base32、导入解析、二维码识别、存储、本地化、CLI
Sources/Totp/          AppKit 菜单栏 / 弹窗 / 管理窗口 / SwiftUI 界面
Tests/TotpCoreTests/   Swift Testing 单元测试
tools/icon.icns            预生成的应用图标（单张 256px）
resources/en.lproj/        英文 InfoPlist.strings（摄像头权限说明）
build/Info.plist           App bundle 配置
Makefile                   构建、打包、签名、测试
```

## 测试

```bash
make test
```

覆盖 RFC 6238 官方向量（SHA1/SHA256/SHA512）、Base32 编解码、`otpauth://` 解析与导出往返、Google Authenticator protobuf 迁移、HOTP 跳过、去重、持久化、文件权限、二维码识别与生成往返、CLI 输出与错误处理、本地化等。
