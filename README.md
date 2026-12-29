# totp

一个只在本机运行的 macOS 菜单栏 TOTP 验证码工具。Swift + AppKit/SwiftUI 原生实现，没有网络请求、没有云同步。

![菜单栏快捷面板](docs/popover.png)

![管理窗口](docs/manage.png)

## 功能

- **菜单栏图标**：点击盾牌图标弹出快捷面板，默认显示最近使用的 15 个验证码（数量可在 5–30 之间调整）；输入关键字可搜索全部验证码；点击一行直接复制 6/8 位验证码，然后自动收起面板。
- **独立管理窗口**：搜索、复制、编辑名称、删除、手动添加、查看倒计时。
- **多种导入方式**
  - 使用摄像头直接扫描二维码（仅识别二维码，画面仅在本机处理）；
  - 从二维码截图 / PNG / JPG / HEIC 图片识别；
  - 导入 Google Authenticator 的「导出账号」二维码图片（`otpauth-migration://...`，支持多张分批二维码，重复项自动跳过）；
  - 直接粘贴 `otpauth://` 链接、Google Authenticator 迁移链接，或 Base32 密钥。
- **导出**：管理窗口点「导出」，把全部验证码保存为 `.txt` 文件，每行一个 `otpauth://totp/...` 链接，可导入其他认证器或重新导入本应用。
- **单条导出**：每行右侧的导出按钮可预览二维码，保存为 PNG，或复制/保存该条目的 `otpauth://` 文本。
- 支持 SHA1 / SHA256 / SHA512、6 位 / 8 位验证码、自定义周期。
- 界面默认跟随系统语言，可在管理窗口右上角 `⋯` → 语言中切换为中文或 English。
- 验证码每秒刷新，快捷面板和管理窗口都显示剩余秒数；剩余 ≤ 5 秒时倒计时变橙。
- 数据只写入本机 Application Support，权限 `0600`。

## 构建

要求：

- macOS 13 或更新（已在 M1 Max / macOS 27.2 上验证）；
- Swift 6.4 工具链；
- 本机只有 Command Line Tools 也能构建（见下面的 SDK 说明）。

```bash
make app       # 生成 dist/totp.app
make run       # 构建并打开
make install   # 安装到 ~/Applications
make test      # 运行核心单元测试

# 或直接运行已构建的 app
open dist/totp.app
```

全新安装首次打开是空列表，点菜单栏图标 →「管理全部验证」→ 导入或添加。

### 关于 SDK（本机 CLT 环境）

这台机器只安装了 Xcode Command Line Tools，没有完整 Xcode。macOS 27 SDK 里的 SwiftUI 把 `@State` 等改成了编译器宏，而 `SwiftUIMacros` 插件只随完整 Xcode 提供，CLT 里没有：

```
external macro implementation type 'SwiftUIMacros.StateMacro' could not be found
```

CLT 同时安装了 `MacOSX26.5.sdk`，其中的 SwiftUI 仍使用普通 property wrapper。Makefile 会优先用这个 SDK 编译（`--sdk /Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk`），从而不需要完整 Xcode。如果该 SDK 不存在，会自动回退到默认 SDK；此时若默认 SDK 是 macOS 27，请安装完整 Xcode，或让 `SDK_26` 指向一个可用 SDK。

`make test` 也不需要 XCTest：测试使用 Swift Testing，Makefile 会自动把 CLT 里的 `TestingMacros` 插件路径传给 `swift test`。

## 发布 Release

推送 `v*` 标签会触发 `.github/workflows/release.yml`：

```bash
git tag v0.1.0
git push origin v0.1.0
```

- Runner 使用 `macos-15`（Apple Silicon / arm64），构建时会校验 `lipo -archs` 只有 `arm64`
- Release 只上传一个 `totp-macos-arm64.zip`，压缩包内只有 `totp.app`
- 不包含源码、脚本、校验文件或其他资产
- GitHub 仍会自动显示 Source code (zip/tar.gz) 链接，这是 GitHub 平台行为，无法关闭
- App 使用 ad-hoc 签名；从浏览器下载后如果 Gatekeeper 拦截，右键「打开」，或执行：

```bash
xattr -dr com.apple.quarantine /path/to/totp.app
```

## 使用

### 菜单栏面板

- 左键点击盾牌图标打开面板。搜索框自动获得焦点。
- 默认显示最近使用的 15 个验证码；点击底部「最近使用 · N 个」菜单，或在管理窗口右上角 ⋯ 菜单里选择「快捷面板显示数量」，即可在 5–30 之间调整（设置会自动保存）。
- 面板高度会按数量和屏幕高度自适应，放不下时可滚动。
- 输入关键字后搜索全部验证码（发行方、账户均可匹配）。
- 每行右侧显示当前验证码的剩余秒数，与进度条共用已有的每秒刷新，不额外启动计时器。
- 点击任意一行复制当前验证码，面板会在约 0.4 秒后收起。
- `Esc` 收起面板；`⌘O` 打开管理窗口；右键图标可打开菜单。

### 管理窗口

- **导入**：粘贴链接/密钥，用摄像头扫码，或从二维码截图/图片导入。
- **添加**：手动填写发行方、账户、Base32 密钥、算法、位数、周期。
- **导出**：把全部条目保存为 `.txt`，每行一个 `otpauth://totp/...` 链接（包含发行方、账户、密钥、算法、位数、周期）。导出文件包含明文密钥，请妥善保管。
- 每行最右侧：复制、导出、编辑名称、删除。导出会打开单条导出面板，二维码和 `otpauth://` 文本都可以保存。
- 顶部搜索框实时过滤，列表按发行方字母排序。
- `⌘W` 关闭窗口，`⌘Q` 退出。

### 导入 Google Authenticator

1. 在 Google Authenticator 中打开「转移验证码」→「导出账号」；
2. 选择要导出的账号，生成二维码；
3. 在 totp 管理窗口点「导入」→「摄像头扫码」，把二维码对准摄像头；也可以截图保存后用「从图片导入…」；
5. 若 Google Authenticator 生成了多张二维码，逐张截图并导入即可；
6. 已经存在的账号会自动跳过，不会重复添加。

### 支持粘贴的内容

每行一条，可以混合：

```
otpauth://totp/GitHub:alice?secret=JBSWY3DPEHPK3PXP&issuer=GitHub
otpauth-migration://offline?data=...
JBSW Y3DP EHPK 3PXP
```

纯 Base32 密钥也支持分组（如 `JBSW Y3DP EHPK 3PXP`）。

### 命令行

同一个可执行文件支持命令行读取当前验证码，不需要额外安装 CLI：

```bash
# 直接运行
~/Applications/totp.app/Contents/MacOS/totp code github
~/Applications/totp.app/Contents/MacOS/totp list

# 或建软链接后使用
ln -s ~/Applications/totp.app/Contents/MacOS/totp /usr/local/bin/totp
totp code github       # 输出原始数字验证码
totp list              # 每行：名称<TAB>账户<TAB>验证码
totp help
```

- 查询会匹配发行方、账户和名称；`code` 匹配到多个条目时会报错并列出候选。
- 支持 `--data <entries.json>` 或环境变量 `TOTP_DATA_PATH` 指定数据文件。
- 在终端直接运行 `totp`（无参数）会显示帮助；通过 Finder / `open` 启动时仍进入菜单栏应用，CLI 模式不会初始化界面。

## 数据与安全

- 数据文件：`~/Library/Application Support/totp/entries.json`
- 目录权限 `0700`，文件权限 `0600`
- 如果之前运行过 Kelpfish 版本，首次启动会把旧目录 `~/Library/Application Support/Kelpfish/entries.json` 复制到新位置。
- 密钥以 Base32 明文保存，**没有**使用 Keychain 或额外加密。请确保已开启 FileVault，不要把这个文件放进不可信的同步目录。
- 应用不会发起任何网络请求。
- 导出的 `.txt` / 二维码 PNG 文件同样是明文密钥；尽量只保存在本机，使用后及时删除。导出文件权限会设为 `0600`。
- 应用使用 ad-hoc 签名，仅在本机使用。

## 限制

- 只支持 TOTP；导入 HOTP 条目时会跳过并提示。
- 不支持 MD5 算法。
- 不支持 iCloud/多设备同步、Touch ID 解锁。
- 多显示器时，菜单栏图标由 macOS 放在当前活动显示器的菜单栏；如果使用 Bartender / Ice，请确保 totp 没有被隐藏。

## 项目结构

```
Sources/TotpCore/      TOTP、Base32、导入解析、二维码图片识别、存储、本地化
Sources/Totp/          AppKit 菜单栏 / 弹窗 / 管理窗口 / SwiftUI 界面
Tests/TotpCoreTests/   Swift Testing 单元测试
tools/icon.icns            预生成的应用图标（单张 256px，直接使用）
resources/en.lproj/        英文 InfoPlist.strings（摄像头权限说明）
build/Info.plist           App bundle 配置
Makefile                   构建、打包、签名、测试
```

## 测试

```bash
make test
```

覆盖 RFC 6238 官方向量（SHA1/SHA256/SHA512）、Base32 编解码、`otpauth://` 解析与导出往返、Google Authenticator protobuf 迁移数据、HOTP 跳过、去重、存储持久化、文件权限、二维码图片识别与生成往返、CLI 输出与错误处理等。
