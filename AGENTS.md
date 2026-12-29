# AGENTS.md

本文件是给在此仓库工作的代码代理的上下文说明。产品名是小写 `totp`，协议名写作 TOTP。

## 项目概览

- 原生 macOS 菜单栏 TOTP 验证码工具，Swift + AppKit + SwiftUI。
- 目标系统：macOS 13+；当前在 M1 Max / macOS 27.2 上开发和验证。
- App bundle：`dist/totp.app`；Bundle ID：`com.lawxen.totp`；`LSUIElement`（无 Dock 图标，只在菜单栏显示）。
- 没有第三方依赖，不发起网络请求。
- 数据只保存在本机，密钥以 Base32 明文存储（见「数据与隐私」）。

## 常用命令

```bash
make app       # 生成 dist/totp.app（release + 图标 + ad-hoc 签名）
make run       # 构建并打开
make install   # 安装到 ~/Applications
make test      # 运行全部核心测试（当前 47 项，8 个 suite）
make clean     # 清理 .build、dist、生成图标

open dist/totp.app
```

**请优先使用 `make`，不要直接 `swift build` / `swift test`。** 本机只有 Command Line Tools，默认的 macOS 27 SDK 存在 SwiftUI 宏插件缺失和 XCTest 缺失问题，Makefile 会统一处理 SDK 和测试插件路径（见下）。

开发调试参数：

```bash
open dist/totp.app --args --manage
open dist/totp.app --args --popover
open dist/totp.app --args --data /tmp/totp-demo/entries.json --manage
```

- `--manage`：启动后打开管理窗口。
- `--popover`：启动后打开快捷面板。
- `--data <entries.json>` / 环境变量 `TOTP_DATA_PATH`：使用临时数据文件，不读写用户真实数据。
- 环境变量 `TOTP_SHOW_MANAGE=1` / `TOTP_SHOW_POPOVER=1` 等价于对应启动参数。

## 构建环境

本机只有 Xcode Command Line Tools，没有完整 Xcode。

- macOS 27 SDK 的 SwiftUI 使用 `SwiftUIMacros` 编译器插件，CLT 不包含；直接构建会报：
  `external macro implementation type 'SwiftUIMacros.StateMacro' could not be found`
- Makefile 自动使用 CLT 自带的 `MacOSX26.5.sdk` 编译 UI（该 SDK 的 SwiftUI 仍是普通 property wrapper）。
- CLT 也不带 XCTest；测试使用 Swift Testing。Makefile 会把 `TestingMacros` 插件路径传给 `swift test`。
- 如安装了完整 Xcode，可以去掉 SDK 覆盖，但不要随意改动 Makefile 中的兼容逻辑。
- App 使用 ad-hoc 签名；重新构建后从 `dist/totp.app` 运行。

## 发布

- `.github/workflows/release.yml`：推送 `v*` tag 时在 `macos-15`（arm64）构建并创建 GitHub Release。
- Release 只允许上传 `totp-macos-arm64.zip`，里面只有 `totp.app`；不要添加 x86/universal 或其他 asset。
- GitHub 自动生成的 Source code 链接无法移除。
- App 是 ad-hoc 签名；下载后可能需要在 Finder 右键打开，或去 quarantine。

## 目录结构

```text
Sources/TotpCore/
  TOTP.swift          RFC 6238 验证码
  Base32.swift        Base32 编解码/归一化
  Entry.swift         条目模型
  EntryStore.swift    JSON 存储、去重、迁移、权限
  ImportParser.swift  otpauth/Google Authenticator/Base32 导入
  OTPAuthURI.swift    otpauth:// 导出与导出文本
  QRCodeImage.swift   单条导出用的二维码生成
  ImageQRDecoder.swift 图片二维码识别（CIDetector）
  TotpCLI.swift       命令行 code/list/help 实现（纯逻辑，可测试）
  L10n.swift          中英文本地化表与语言解析（跟随系统/中文/英文）

Sources/Totp/
  main.swift          NSApplication 入口（accessory）
  AppDelegate.swift   状态栏、NSPopover、管理窗口、菜单栏高度计算
  AppSettings.swift   UserDefaults 设置（快捷面板显示数量）
  QuickPanelView.swift 菜单栏快捷面板
  ManageView.swift    管理窗口、导入/导出入口
  AddEntrySheet.swift
  EditEntrySheet.swift
  EntryExportSheet.swift 单条导出（二维码/文本）
  ImportSheet.swift
  CameraScannerView.swift 摄像头二维码扫码导入（AVFoundation）
  Theme.swift         通用 UI 组件

Tests/TotpCoreTests/  Swift Testing 测试
.github/workflows/release.yml  tag 触发的 arm64 Release
tools/icon.icns       预生成的应用图标（单张 256px；直接拷贝进 bundle）
resources/en.lproj/   英文 InfoPlist.strings（摄像头权限说明）
build/Info.plist      App bundle 配置（已提交）
docs/                 README 截图（已提交）
```

## 不能无意破坏的行为

### 命令行

- 同一个可执行文件：`totp code [查询] [--data <path>]`、`totp list [查询] [--data <path>]`、`totp help`；终端里无参数运行 `totp` 显示帮助，Finder/`open` 无参数启动仍进入菜单栏应用。
- CLI 在创建 `NSApplication` 前直接退出，不初始化 UI；支持 `TOTP_DATA_PATH`，不要额外拆一个可执行文件（避免增加体积）。
- CLI 使用 `EntryStore(readOnly: true)`：不迁移、不改权限、损坏文件不改名；输出名称/账户前过滤控制字符与 bidi 控制符。
- CLI 输出验证码但不输出 secret；测试只用临时 `--data` 文件。

### 菜单栏快捷面板

- 默认显示最近使用的 **15** 个验证码，可在 **5–30** 之间调整。
- 设置保存在 UserDefaults 的 `quickPanelLimit`，默认 15；选项在 `AppSettings.quickPanelLimitOptions`。
- 调整入口有两处：快捷面板底部数量菜单、管理窗口右上角 `⋯` 菜单。
- 面板高度由 `QuickPanelLayout.height(rowCount:availableHeight:)` 根据行数和屏幕可用高度计算；改行高、header/footer 高度时必须同步更新公式。快捷面板内调整显示数量时会同步调整 `NSPopover` 高度。
- 每行右侧显示剩余秒数（与进度条共用已有的每秒刷新，不额外起 timer）。
- 输入关键字时搜索全部条目；点击一行复制原始数字验证码，约 0.45 秒后关闭面板并更新最近使用排序。

### 管理窗口

- 支持添加、编辑名称、删除、复制、导入、全量导出和单条导出。
- 列表按发行方/账户排序；倒计时每秒刷新。
- 删除有确认，导出按钮在没有条目时禁用。

### 导入

- 支持 `otpauth://totp/...` 链接。
- 支持 Google Authenticator `otpauth-migration://`（protobuf；多张分批二维码；HOTP/MD5 跳过并提示）。
- 支持纯 Base32 密钥，包括 `JBSWY 3DP...` 这种分组写法。
- 支持图片二维码（PNG/JPG/HEIC 等截图/照片）。
- 支持摄像头扫码导入（AVFoundation `AVCaptureVideoDataOutput` + `ImageQRDecoder.decodeUpright` 识别二维码）；关闭扫码界面时必须停止并释放 `AVCaptureSession`。
- 去重键包含发行方、账户、密钥、算法、位数、周期。

### 导出

- 管理窗口「导出」把全部条目保存为 `.txt`，每行一个 `otpauth://totp/...`。
- 每行的导出按钮打开单条导出 sheet：二维码预览、保存二维码 PNG、复制或保存 otpauth 文本；保存文件 `0600`。
- 包含 `issuer`、账户、`secret`、`algorithm`、`digits`、`period`；中文和特殊字符百分号编码。
- 导出文件会设为 `0600`，因为包含明文密钥。
- `OTPAuthURI` 的导入→导出→导入往返测试必须保持通过；二维码生成后必须能被 `ImageQRDecoder` 解回同一 URI。

### 存储

- 正式数据：`~/Library/Application Support/totp/entries.json`，目录 `0700`，文件 `0600`。
- 写入必须走 `EntryStore` 的原子保存逻辑，不要直接写 JSON 文件。
- 首次以默认路径启动时，如果存在旧版 `~/Library/Application Support/Kelpfish/entries.json` 且新文件不存在，会复制迁移（旧文件保留）。
- 改变数据路径、应用名或 bundle id 时必须考虑数据迁移影响。

### 性能约束

- 验证码 / 剩余秒数 / 进度条放在 `TOTPCodeDisplay` 中，由面板共享的 `SecondClock`（单个 timer，对齐整秒）驱动；不要包整行，meta、按钮、hover 状态应在外面。
- 验证码用 `TOTPCodeCache` 按时间步缓存 HMAC 结果，每秒只更新剩余秒数。
- 关闭的 popover 和管理窗口必须释放 SwiftUI 内容（`AppDelegate.popoverDidClose` / `windowWillClose`），避免隐藏的每秒刷新。
- 管理窗口最小化或应用隐藏时暂停 `SecondClock`，恢复时立即刷新当前时间并重启 timer。
- 列表的过滤/排序每个 body 只算一次；不要在 `ForEach` 行内重复访问 `filteredEntries` 计算属性。
- 摄像头扫码只使用系统 AVFoundation + CoreImage（`AVCaptureVideoDataOutput` + `ImageQRDecoder.decodeUpright`），不引入第三方依赖；扫码界面关闭后必须停止 session。

### UI 约定

- 面向用户的文案通过 `L10n.t` / `L10n.f` 取词，默认跟随系统语言（中文/英文，其他语言回退英文）；设置保存在 UserDefaults `appLanguage`（`system`/`zh`/`en`），入口在管理窗口 `⋯` → 语言。新增文案必须同时补充 `L10n.swift` 的英文翻译，不要引入资源 bundle。
- 使用系统颜色、系统字体和 SF Symbols，自动适配深色模式。
- 应用是 accessory/`LSUIElement`，不要加 Dock 图标或主窗口。
- 应用名保持小写 `totp`；文档里协议名用大写 TOTP。

## 数据与隐私（重要）

- **不要读取、打印、提交或截图用户的真实验证码。**
- 调试 UI 或截图时，使用 `--data /tmp/...` 指向临时 store，并在完成后删除。
- 测试必须使用 `EntryStore(fileURL:)` 和临时目录，绝不能碰 `~/Library/Application Support/totp/entries.json`。
- 导出文件包含明文密钥；不要提交到仓库，使用完提醒用户删除。
- 不要在日志、测试失败信息、截图中输出 secret。
- 不引入网络请求、遥测或云同步。
- 不删除用户的 Application Support 数据或旧版备份，除非用户明确要求。

## 开发约定

- 纯逻辑放在 `TotpCore`，UI 放在 `Totp`；核心逻辑应可单元测试。
- 测试只用 Swift Testing（`import Testing`、`@Test`、`#expect`、`#require`），不要引入 XCTest。
- Package.swift 使用 tools 6.0，但所有 target 锁定 `swiftLanguageMode(.v5)`；不要无必要切到 Swift 6 严格并发。
- 不增加外部依赖；使用系统框架（CryptoKit、CoreImage、SwiftUI、AppKit）。
- 保持 JSON schema（`version: 1`、`entries`）和 `Entry` 字段兼容；旧 Kelpfish 数据依赖这个格式。
- 保持 otpauth 导入/导出字段和百分号编码行为；相关测试在 `OTPAuthURITests`。
- 修改 UI 时同步更新 README 和 `docs/` 截图；截图使用临时演示数据。
- 不要提交 `.build/`、`dist/`、`build/totp.icns`、`build/totp.iconset/`；`build/Info.plist` 需要提交。
- Git：仅在用户明确要求时 commit/push；提交到当前分支，不新建/切换分支，不使用 `--force`，不 amend 已推送的提交，不提交密钥或用户数据。

## 验收清单

1. `make test` 全部通过（当前 47 项，8 个 suite）。
2. `make app` 成功并完成 ad-hoc 签名。
3. 手动冒烟：菜单栏图标 → 快捷面板搜索/复制；管理窗口添加/删除/复制；从图片导入二维码；全量导出与单条二维码/文本导出后再导入。
4. 数据相关改动：确认目录 `0700`、文件 `0600`，旧数据迁移仍可用。
5. 更新 README / 截图（如涉及 UI）。

## 故障排查

- `SwiftUIMacros.StateMacro ... could not be found`：用 `make`（SDK 26.5）或安装完整 Xcode。
- `unable to resolve module dependency: 'XCTest'`：本机 CLT 没有 XCTest；用 `make test`（Swift Testing + 插件路径）。
- 菜单栏看不到盾牌图标：状态项由 macOS 放在当前活动显示器；检查是否被 Bartender / Ice 隐藏，或菜单栏过满。
- 旧版数据看不到：确认 `~/Library/Application Support/Kelpfish/entries.json` 存在，且新版默认路径尚无文件；首次以默认路径启动会迁移。
- 快捷面板高度不对：检查 `AppDelegate.quickPanelHeight()` 与 SwiftUI 行高/header/footer 高度是否一致。

## 已知限制

- 仅支持 TOTP；HOTP 和 MD5 不支持，导入时会跳过并提示。
- 摄像头扫码需要系统摄像头权限（`NSCameraUsageDescription`）；不可用时仍可使用图片导入。
- 密钥明文保存，不使用 Keychain；导出的 `.txt` 同样是明文。
- 不支持 iCloud/多设备同步、Touch ID 解锁。
- 菜单栏图标位置受 macOS 多显示器和菜单栏管理工具影响。
