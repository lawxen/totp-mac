import Foundation

public struct CLIOutput: Equatable {
    public var exitCode: Int32
    public var standardOutput: String
    public var standardError: String

    public init(exitCode: Int32 = 0, standardOutput: String = "", standardError: String = "") {
        self.exitCode = exitCode
        self.standardOutput = standardOutput
        self.standardError = standardError
    }
}

public enum TotpCLI {
    public static var usage: String {
        [
            L10n.t("用法:"),
            L10n.t("  totp code [查询] [--data <entries.json>]   输出匹配条目的当前验证码"),
            L10n.t("  totp list [查询] [--data <entries.json>]   输出匹配条目的名称、账户和验证码"),
            L10n.t("  totp help                                  显示此帮助"),
            "",
            L10n.t("不提供子命令时启动菜单栏应用。查询会匹配发行方、账户和名称。")
        ].joined(separator: "\n")
    }

    public static func shouldHandle(_ arguments: [String]) -> Bool {
        guard let first = arguments.first else { return false }
        return first == "code" || first == "list" || first == "help"
            || first == "-h" || first == "--help"
    }

    public static func run(arguments: [String], now: Date = Date()) -> CLIOutput {
        guard let command = arguments.first else {
            return CLIOutput(standardOutput: usage + "\n")
        }
        if command == "help" || command == "-h" || command == "--help" {
            return CLIOutput(standardOutput: usage + "\n")
        }
        guard command == "code" || command == "list" else {
            return CLIOutput(
                exitCode: 2,
                standardError: L10n.f("未知命令：%@", clean(command)) + "\n\n\(usage)\n"
            )
        }

        var dataPath: String?
        var queryParts: [String] = []
        let rest = Array(arguments.dropFirst())
        var index = 0
        while index < rest.count {
            let argument = rest[index]
            if argument == "--data" {
                guard index + 1 < rest.count else {
                    return CLIOutput(exitCode: 2, standardError: L10n.t("--data 缺少路径") + "\n")
                }
                dataPath = rest[index + 1]
                index += 2
                continue
            }
            if argument.hasPrefix("--data=") {
                dataPath = String(argument.dropFirst("--data=".count))
                index += 1
                continue
            }
            if argument == "-h" || argument == "--help" {
                return CLIOutput(standardOutput: usage + "\n")
            }
            if argument.hasPrefix("-") {
                return CLIOutput(
                    exitCode: 2,
                    standardError: L10n.f("未知选项：%@", clean(argument)) + "\n"
                )
            }
            queryParts.append(argument)
            index += 1
        }

        let store = makeStore(dataPath: dataPath)
        let query = queryParts.joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let entries = store.entries.filter { $0.matches(query) }
        if entries.isEmpty {
            return CLIOutput(
                exitCode: 1,
                standardError: (query.isEmpty
                    ? L10n.t("尚无验证码，请先在管理窗口中添加或导入。")
                    : L10n.f("未找到匹配「%@」的验证码。", clean(query))) + "\n"
            )
        }

        switch command {
        case "code":
            if entries.count > 1 && !query.isEmpty {
                let exact = entries.filter { entry in
                    entry.title.caseInsensitiveCompare(query) == .orderedSame
                        || entry.account.caseInsensitiveCompare(query) == .orderedSame
                        || (!entry.issuer.isEmpty
                            && entry.issuer.caseInsensitiveCompare(query) == .orderedSame)
                }
                if exact.count == 1 {
                    return codeOutput(for: exact[0], now: now)
                }
            }
            if entries.count > 1 {
                let candidates = entries.map { clean(displayName($0)) }
                    .joined(separator: "\n  - ")
                return CLIOutput(
                    exitCode: 1,
                    standardError: L10n.t("匹配到多个验证码，请指定更精确的名称：")
                        + "\n  - \(candidates)\n"
                )
            }
            return codeOutput(for: entries[0], now: now)
        default:
            var output = ""
            for entry in entries {
                let code = entry.code(at: now)?.code ?? "------"
                output += "\(clean(entry.title))\t\(clean(entry.account))\t\(code)\n"
            }
            return CLIOutput(standardOutput: output)
        }
    }

    private static func makeStore(dataPath: String?) -> EntryStore {
        if let dataPath, !dataPath.isEmpty {
            return EntryStore(fileURL: URL(fileURLWithPath: dataPath), readOnly: true)
        }
        let environment = ProcessInfo.processInfo.environment
        if let path = environment["TOTP_DATA_PATH"], !path.isEmpty {
            return EntryStore(fileURL: URL(fileURLWithPath: path), readOnly: true)
        }
        return EntryStore(readOnly: true)
    }

    private static func codeOutput(for entry: Entry, now: Date) -> CLIOutput {
        guard let result = entry.code(at: now) else {
            return CLIOutput(
                exitCode: 1,
                standardError: L10n.f("「%@」的密钥无效。", clean(entry.title)) + "\n"
            )
        }
        return CLIOutput(standardOutput: result.code + "\n")
    }

    private static func displayName(_ entry: Entry) -> String {
        let account = entry.account.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !account.isEmpty, account != entry.title else { return entry.title }
        return "\(entry.title) (\(account))"
    }

    /// Replaces terminal control/format characters (ANSI escapes, newlines,
    /// tabs, bidi overrides, etc.) so imported names cannot inject terminal
    /// sequences or break the TSV output of `totp list`.
    private static func clean(_ text: String) -> String {
        var result = ""
        result.reserveCapacity(text.count)
        for scalar in text.unicodeScalars {
            let value = scalar.value
            let isControl = value < 0x20 || value == 0x7F || (0x80 ... 0x9F).contains(value)
            let isFormat = (0x200B ... 0x200F).contains(value)
                || (0x202A ... 0x202E).contains(value)
                || (0x2060 ... 0x206F).contains(value)
                || value == 0xFEFF
            let isSeparator = value == 0x2028 || value == 0x2029
            if isControl || isFormat || isSeparator {
                result.append(" ")
            } else {
                result.append(String(scalar))
            }
        }
        return result
    }
}
