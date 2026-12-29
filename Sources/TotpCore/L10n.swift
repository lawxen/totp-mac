import Foundation

public enum AppLanguage: String, CaseIterable {
    case system
    case zh
    case en

    public var displayName: String {
        switch self {
        case .system:
            return L10n.t("跟随系统")
        case .zh:
            return "中文"
        case .en:
            return "English"
        }
    }
}

/// Tiny in-code localization table. Chinese is the source language; English
/// strings are looked up by the Chinese source text. Keeping the table in code
/// avoids resource bundles and lets the language switch at runtime.
public enum L10n {
    public static let settingKey = "appLanguage"

    public static func resolve(selectedRaw: String?, preferredLanguages: [String]) -> AppLanguage {
        if let selectedRaw,
           let selected = AppLanguage(rawValue: selectedRaw),
           selected != .system {
            return selected
        }
        let preferred = preferredLanguages.first?.lowercased() ?? "en"
        return preferred.hasPrefix("zh") ? .zh : .en
    }

    public static var effectiveLanguage: AppLanguage {
        resolve(
            selectedRaw: UserDefaults.standard.string(forKey: settingKey),
            preferredLanguages: Locale.preferredLanguages
        )
    }

    public static func t(_ key: String) -> String {
        string(key, language: effectiveLanguage)
    }

    public static func f(_ key: String, _ arguments: String...) -> String {
        format(key, language: effectiveLanguage, arguments: arguments)
    }

    public static func string(_ key: String, language: AppLanguage) -> String {
        guard language == .en else { return key }
        return english[key] ?? key
    }

    public static func format(_ key: String, language: AppLanguage, arguments: [String]) -> String {
        var remainder = string(key, language: language)[...]
        var result = ""
        for argument in arguments {
            guard let range = remainder.range(of: "%@") else { break }
            result += remainder[..<range.lowerBound]
            result += argument
            remainder = remainder[range.upperBound...]
        }
        result += remainder
        return result
    }

        private static let english: [String: String] = {
        var table: [String: String] = [:]
        for line in englishTable.split(separator: "\n", omittingEmptySubsequences: true) {
            guard let separator = line.range(of: "|||") else { continue }
            table[String(line[..<separator.lowerBound])] = String(line[separator.upperBound...])
        }
        return table
    }()

    private static let englishTable = """
    密钥不是有效的 Base32 字符串|||Secret is not a valid Base32 string
    密钥太短，至少需要 8 字节|||Secret is too short; at least 8 bytes are required
    不支持的算法 %@|||Unsupported algorithm %@
    位数必须在 4 到 10 之间|||Digits must be between 4 and 10
    周期必须在 5 到 300 秒之间|||Period must be between 5 and 300 seconds
    未命名验证码|||Unnamed code
    %@ · %@ 位 · %@ 秒|||%@ · %@ digits · %@s
    已存在相同的验证码|||This code already exists
    验证码不存在|||Code not found
    「%@」密钥无效，已跳过|||“%@” has an invalid secret; skipped
    数据不完整|||Incomplete data
    字段编号无效|||Invalid field number
    不支持的字段编码 %@|||Unsupported field encoding %@
    内容为空|||Content is empty
    没有发现可导入的验证码|||No importable codes found
    无法识别的输入（%@ 个字符）|||Unrecognized input (%@ characters)
    otpauth 链接格式错误|||Invalid otpauth link
    暂不支持 %@，只支持 TOTP|||%@ is not supported; only TOTP is supported
    链接中缺少有效的 secret|||Link is missing a valid secret
    无效的位数 %@|||Invalid digits: %@
    无效的周期 %@|||Invalid period: %@
    Google Authenticator 导出链接格式错误|||Invalid Google Authenticator export link
    导出链接中缺少 data 参数|||Export link is missing the data parameter
    二维码数据不是有效的 Base64|||QR data is not valid Base64
    导出数据解析失败：%@|||Failed to parse export data: %@
    导出数据中没有验证码|||No codes found in export data
    验证码条目解析失败：%@|||Failed to parse code entry: %@
    「%@」缺少密钥，已跳过|||“%@” is missing a secret; skipped
    「%@」是 HOTP，暂不支持，已跳过|||“%@” is HOTP, which is not supported; skipped
    「%@」使用 MD5，暂不支持，已跳过|||“%@” uses MD5, which is not supported; skipped
    未命名|||Unnamed
    用法:|||Usage:
      totp code [查询] [--data <entries.json>]   输出匹配条目的当前验证码|||  totp code [query] [--data <entries.json>]   Print the current code for a matching entry
      totp list [查询] [--data <entries.json>]   输出匹配条目的名称、账户和验证码|||  totp list [query] [--data <entries.json>]   List name, account, and code for matching entries
      totp help                                  显示此帮助|||  totp help                                  Show this help
    不提供子命令时启动菜单栏应用。查询会匹配发行方、账户和名称。|||Without a subcommand, starts the menu bar app. Queries match issuer, account, and name.
    未知命令：%@|||Unknown command: %@
    --data 缺少路径|||--data requires a path
    未知选项：%@|||Unknown option: %@
    尚无验证码，请先在管理窗口中添加或导入。|||No codes yet. Add or import them in the management window first.
    未找到匹配「%@」的验证码。|||No code matches “%@”.
    匹配到多个验证码，请指定更精确的名称：|||Multiple codes matched; specify a more precise name:
    「%@」的密钥无效。|||“%@” has an invalid secret.
    跟随系统|||Follow System
    语言|||Language
    totp 验证码|||totp codes
    打开管理窗口|||Open Management Window
    快捷面板|||Quick Panel
    打开数据文件夹|||Open Data Folder
    退出 totp|||Quit totp
    关于 totp|||About totp
    隐藏 totp|||Hide totp
    编辑|||Edit
    撤销|||Undo
    重做|||Redo
    剪切|||Cut
    复制|||Copy
    粘贴|||Paste
    全选|||Select All
    窗口|||Window
    关闭|||Close
    最小化|||Minimize
    添加验证码|||Add Code
    手工填写 Base32 密钥；也可以回到管理窗口导入。|||Enter a Base32 secret manually, or import from the management window.
    发行方|||Issuer
    账户|||Account
    密钥|||Secret
    隐藏|||Hide
    显示|||Show
    通常是 16 或 32 位 Base32 字符，空格会被忽略。|||Usually 16 or 32 Base32 characters; spaces are ignored.
    算法|||Algorithm
    位数|||Digits
    6 位|||6 digits
    8 位|||8 digits
    周期（秒）|||Period (seconds)
    取消|||Cancel
    添加|||Add
    周期必须是 5 到 300 之间的整数|||Period must be an integer between 5 and 300
    已添加|||Added
    编辑验证码|||Edit Code
    密钥、算法、位数和周期不会随名称修改。|||Secret, algorithm, digits, and period cannot be changed here.
    保存|||Save
    已保存|||Saved
    导出验证码|||Export Code
    二维码生成失败|||Failed to generate QR code
    otpauth 文本|||otpauth text
    复制文本|||Copy Text
    保存文本…|||Save Text…
    保存二维码…|||Save QR Code…
    导出内容包含明文密钥，请妥善保管。|||Export contains the plaintext secret; keep it safe.
    已复制 otpauth 文本|||Copied otpauth text
    导出 otpauth 文本|||Export otpauth Text
    已保存文本|||Text saved
    保存失败：%@|||Save failed: %@
    导出二维码|||Export QR Code
    已保存二维码|||QR code saved
    导入验证码|||Import Codes
    支持 otpauth:// 链接、Google Authenticator 导出的链接，以及 Base32 密钥；每行一条。|||Supports otpauth:// links, Google Authenticator export links, and Base32 secrets, one per line.
    摄像头扫码|||Scan with Camera
    从图片导入…|||Import from Image…
    正在识别…|||Recognizing…
    支持摄像头 / 二维码截图 / 照片|||Camera, QR screenshots, or photos
    粘贴链接或密钥|||Paste link or secret
    Google Authenticator：转移验证码 → 导出账号 → 显示二维码 → 用「摄像头扫码」或「从图片导入」。|||Google Authenticator: Transfer codes → Export accounts → Show QR code → use Scan with Camera or Import from Image.
    导入|||Import
    已导入 %@ 个验证码|||Imported %@ verification codes
    ，跳过 %@ 个|||, skipped %@
    已跳过 %@ 个已存在的验证码。|||Skipped %@ existing verification codes.
    没有可导入的验证码。|||No codes to import.
    未在图片中找到二维码，请换一张更清晰的截图或照片。|||No QR code found in the image. Try a clearer screenshot or photo.
    未获得摄像头权限，请在系统设置中允许 totp 使用摄像头。|||Camera access is not allowed. Allow totp to use the camera in System Settings.
    无法访问摄像头。|||Unable to access the camera.
    未检测到可用的摄像头。|||No available camera detected.
    无法启用摄像头图像捕获。|||Unable to start camera capture.
    将二维码放入画面中，识别后会自动导入。|||Place the QR code in the frame; it will be imported automatically.
    删除这个验证码？|||Delete this code?
    删除|||Delete
    已删除|||Deleted
    「%@」删除后无法恢复。|||“%@” cannot be restored after deletion.
    搜索发行方或账户|||Search issuer or account
    从链接、密钥或图片导入|||Import from link, secret, or image
    导出|||Export
    导出全部验证码为 otpauth:// 文本|||Export all verification codes as otpauth:// text
    手动添加验证码|||Add a code manually
    快捷面板显示数量（%@ 个）|||Quick panel count (%@ items)
    %@ 个|||%@ items
    更多|||More
    未找到匹配的验证码|||No matching codes
    还没有验证码|||No codes yet
    导入 Google Authenticator、从图片导入，或手动添加|||Import from Google Authenticator or image, or add manually
    手动添加|||Add Manually
    共 %@ 个验证码|||%@ verification codes total
    · 匹配 %@ 个|||· %@ matched
    数据仅保存在本机|||Data stored only on this device
    还没有验证码可导出|||No codes to export
    导出全部验证码|||Export All Codes
    已导出 %@ 个验证码|||Exported %@ verification codes
    导出失败：%@|||Export failed: %@
    已复制|||Copied
    导出二维码或文本|||Export QR code or text
    搜索验证码|||Search codes
    管理全部验证码|||Manage all codes
    在管理窗口中导入或手动添加|||Import or add codes in the management window
    最近使用 · %@ 个|||Recent · %@ items
    调整快捷面板显示数量（5–30）|||Adjust quick panel count (5–30)
    搜索结果 · %@ 个|||Search results · %@ items
    管理全部验证|||Manage All
    点击复制验证码|||Click to copy code
    """
}
