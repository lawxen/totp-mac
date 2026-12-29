import Foundation

public struct ParsedEntry: Equatable {
    public var issuer: String
    public var account: String
    public var secret: String
    public var algorithm: String
    public var digits: Int
    public var period: Int

    public init(
        issuer: String = "",
        account: String = "",
        secret: String,
        algorithm: String = "SHA1",
        digits: Int = 6,
        period: Int = 30
    ) {
        self.issuer = issuer
        self.account = account
        self.secret = secret
        self.algorithm = algorithm
        self.digits = digits
        self.period = period
    }
}

public struct ParsedImport: Equatable {
    public var entries: [ParsedEntry]
    public var skipped: Int
    public var errors: [String]
    public var duplicates: Int

    public init(
        entries: [ParsedEntry] = [],
        skipped: Int = 0,
        errors: [String] = [],
        duplicates: Int = 0
    ) {
        self.entries = entries
        self.skipped = skipped
        self.errors = errors
        self.duplicates = duplicates
    }
}

private struct ImportFailure: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

private enum ProtoError: LocalizedError {
    case truncated
    case invalidField
    case unsupportedWire(Int)

    var errorDescription: String? {
        switch self {
        case .truncated:
            return L10n.t("数据不完整")
        case .invalidField:
            return L10n.t("字段编号无效")
        case .unsupportedWire(let wire):
            return L10n.f("不支持的字段编码 %@", String(wire))
        }
    }
}

public enum ImportParser {
    public static func parse(_ text: String) -> ParsedImport {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return ParsedImport(errors: [L10n.t("内容为空")])
        }

        var entries: [ParsedEntry] = []
        var errors: [String] = []
        var skipped = 0
        var duplicates = 0
        var seen = Set<String>()

        func consume(_ result: (entries: [ParsedEntry], skipped: Int, errors: [String])) {
            skipped += result.skipped
            errors.append(contentsOf: result.errors)
            for entry in result.entries {
                let key = Entry.duplicateKey(
                    issuer: entry.issuer,
                    account: entry.account,
                    secret: entry.secret,
                    algorithm: entry.algorithm,
                    digits: entry.digits,
                    period: entry.period
                )
                if seen.contains(key) {
                    skipped += 1
                    duplicates += 1
                    continue
                }
                seen.insert(key)
                entries.append(entry)
            }
        }

        for line in trimmed.components(separatedBy: .newlines) {
            let lineValue = line.trimmingCharacters(in: .whitespaces)
            if lineValue.isEmpty { continue }

            if let secret = groupedSecret(lineValue) {
                consume(([ParsedEntry(secret: secret)], 0, []))
                continue
            }

            for token in lineValue.split(whereSeparator: { $0.isWhitespace }).map(String.init) {
                if token.hasPrefix("#") { continue }
                consume(parseToken(token))
            }
        }

        if entries.isEmpty && skipped == 0 && errors.isEmpty {
            errors.append(L10n.t("没有发现可导入的验证码"))
        }
        return ParsedImport(
            entries: entries,
            skipped: skipped,
            errors: errors,
            duplicates: duplicates
        )
    }

    /// Accepts secrets displayed in groups of four, e.g. "JBSW Y3DP EHPK 3PXP".
    private static func groupedSecret(_ line: String) -> String? {
        let parts = line.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard parts.count >= 2 else { return nil }
        guard parts.dropLast().allSatisfy({ $0.count == 4 }) else { return nil }
        guard let last = parts.last, (2 ... 4).contains(last.count) else { return nil }
        let joined = parts.joined()
        guard joined.count >= 16 else { return nil }
        return validatedSecret(joined)
    }

    private static func parseToken(_ token: String) -> (entries: [ParsedEntry], skipped: Int, errors: [String]) {
        let lower = token.lowercased()
        if lower.hasPrefix("otpauth-migration://") {
            return parseMigration(token)
        }
        if lower.hasPrefix("otpauth://") {
            do {
                return ([try parseOTPAuth(token)], 0, [])
            } catch {
                return ([], 0, [error.localizedDescription])
            }
        }
        if let secret = validatedSecret(token), secret.count >= 16 {
            return ([ParsedEntry(secret: secret)], 0, [])
        }
        return ([], 0, [L10n.f("无法识别的输入（%@ 个字符）", String(token.count))])
    }

    private static func parseOTPAuth(_ raw: String) throws -> ParsedEntry {
        guard let components = URLComponents(string: raw),
              components.scheme?.lowercased() == "otpauth" else {
            throw ImportFailure(message: L10n.t("otpauth 链接格式错误"))
        }
        let type = (components.host ?? "").lowercased()
        guard type == "totp" else {
            throw ImportFailure(message: L10n.f("暂不支持 %@，只支持 TOTP", type.uppercased()))
        }

        var query: [String: String] = [:]
        for item in components.queryItems ?? [] {
            query[item.name.lowercased()] = item.value ?? ""
        }

        guard let rawSecret = query["secret"],
              let secret = validatedSecret(rawSecret) else {
            throw ImportFailure(message: L10n.t("链接中缺少有效的 secret"))
        }

        var issuer = (query["issuer"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        var account = components.path
        while account.hasPrefix("/") { account.removeFirst() }
        account = account.trimmingCharacters(in: .whitespacesAndNewlines)

        if let colon = account.firstIndex(of: ":") {
            let prefix = String(account[..<colon]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !prefix.isEmpty && issuer.isEmpty {
                issuer = prefix
            }
            account = String(account[account.index(after: colon)...])
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if !issuer.isEmpty && account.hasPrefix(issuer + ":") {
            account = String(account.dropFirst(issuer.count + 1))
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }

        var algorithm = "SHA1"
        if let rawAlgorithm = query["algorithm"],
           !rawAlgorithm.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            guard let normalized = TOTP.normalizeAlgorithm(rawAlgorithm) else {
                throw ImportFailure(message: L10n.f("不支持的算法 %@", rawAlgorithm))
            }
            algorithm = normalized
        }

        var digits = 6
        if let rawDigits = query["digits"], !rawDigits.isEmpty {
            guard let value = Int(rawDigits), (4 ... 10).contains(value) else {
                throw ImportFailure(message: L10n.f("无效的位数 %@", rawDigits))
            }
            digits = value
        }

        var period = 30
        if let rawPeriod = query["period"], !rawPeriod.isEmpty {
            guard let value = Int(rawPeriod), (5 ... 300).contains(value) else {
                throw ImportFailure(message: L10n.f("无效的周期 %@", rawPeriod))
            }
            period = value
        }

        return ParsedEntry(
            issuer: issuer,
            account: account,
            secret: secret,
            algorithm: algorithm,
            digits: digits,
            period: period
        )
    }

    private static func parseMigration(_ raw: String) -> (entries: [ParsedEntry], skipped: Int, errors: [String]) {
        guard let components = URLComponents(string: raw) else {
            return ([], 0, [L10n.t("Google Authenticator 导出链接格式错误")])
        }
        let dataString = (components.queryItems ?? [])
            .first(where: { $0.name.lowercased() == "data" })?.value
        guard let dataString, !dataString.isEmpty else {
            return ([], 0, [L10n.t("导出链接中缺少 data 参数")])
        }
        guard let payload = decodeBase64Loose(dataString) else {
            return ([], 0, [L10n.t("二维码数据不是有效的 Base64")])
        }
        return parseMigrationPayload(Array(payload))
    }

    private static func parseMigrationPayload(_ bytes: [UInt8]) -> (entries: [ParsedEntry], skipped: Int, errors: [String]) {
        var entries: [ParsedEntry] = []
        var errors: [String] = []
        var skipped = 0
        do {
            try walkProto(bytes) { field, wire, _, data in
                guard field == 1, wire == 2 else { return }
                let result = parseOtpParameters(data)
                entries.append(contentsOf: result.entries)
                skipped += result.skipped
                errors.append(contentsOf: result.errors)
            }
        } catch {
            errors.append(L10n.f("导出数据解析失败：%@", error.localizedDescription))
            return ([], 0, errors)
        }
        if entries.isEmpty && skipped == 0 && errors.isEmpty {
            errors.append(L10n.t("导出数据中没有验证码"))
        }
        return (entries, skipped, errors)
    }

    private static func parseOtpParameters(_ bytes: [UInt8]) -> (entries: [ParsedEntry], skipped: Int, errors: [String]) {
        var secretBytes: [UInt8] = []
        var name = ""
        var issuer = ""
        var algorithmValue: UInt64 = 0
        var digitsValue: UInt64 = 0
        var typeValue: UInt64 = 0

        do {
            try walkProto(bytes) { field, wire, value, data in
                switch field {
                case 1:
                    if wire == 2 { secretBytes = data }
                case 2:
                    if wire == 2 { name = String(decoding: data, as: UTF8.self) }
                case 3:
                    if wire == 2 { issuer = String(decoding: data, as: UTF8.self) }
                case 4:
                    if wire == 0 { algorithmValue = value }
                case 5:
                    if wire == 0 { digitsValue = value }
                case 6:
                    if wire == 0 { typeValue = value }
                default:
                    break
                }
            }
        } catch {
            return ([], 0, [L10n.f("验证码条目解析失败：%@", error.localizedDescription)])
        }

        let displayName = fallbackName(
            name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? issuer.trimmingCharacters(in: .whitespacesAndNewlines)
                : name
        )

        guard !secretBytes.isEmpty else {
            return ([], 0, [L10n.f("「%@」缺少密钥，已跳过", displayName)])
        }
        if typeValue == 1 {
            return ([], 1, [L10n.f("「%@」是 HOTP，暂不支持，已跳过", displayName)])
        }

        var algorithm = "SHA1"
        switch algorithmValue {
        case 2:
            algorithm = "SHA256"
        case 3:
            algorithm = "SHA512"
        case 4:
            return ([], 1, [L10n.f("「%@」使用 MD5，暂不支持，已跳过", displayName)])
        default:
            algorithm = "SHA1"
        }

        let digits = digitsValue == 2 ? 8 : 6
        var issuerName = issuer.trimmingCharacters(in: .whitespacesAndNewlines)
        var account = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if account.isEmpty { account = issuerName }

        if let colon = account.firstIndex(of: ":") {
            let prefix = String(account[..<colon]).trimmingCharacters(in: .whitespacesAndNewlines)
            let suffix = String(account[account.index(after: colon)...])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !prefix.isEmpty {
                if issuerName.isEmpty { issuerName = prefix }
                account = suffix
            }
        }
        if !issuerName.isEmpty && account.hasPrefix(issuerName + ":") {
            account = String(account.dropFirst(issuerName.count + 1))
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }

        let secret = Base32.encode(Data(secretBytes))
        return (
            [ParsedEntry(
                issuer: issuerName,
                account: account,
                secret: secret,
                algorithm: algorithm,
                digits: digits,
                period: 30
            )],
            0,
            []
        )
    }

    private static func validatedSecret(_ raw: String) -> String? {
        guard let normalized = Base32.normalize(raw),
              let data = Base32.decode(normalized),
              data.count >= 8 else {
            return nil
        }
        return normalized
    }

    private static func fallbackName(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? L10n.t("未命名") : trimmed
    }

    private static func decodeBase64Loose(_ raw: String) -> Data? {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        value = value.replacingOccurrences(of: " ", with: "+")

        func padded(_ input: String) -> String {
            let remainder = input.count % 4
            return remainder == 0 ? input : input + String(repeating: "=", count: 4 - remainder)
        }

        if let data = Data(base64Encoded: padded(value)) { return data }
        let urlSafe = value
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        if let data = Data(base64Encoded: padded(urlSafe)) { return data }
        return nil
    }

    private static func walkProto(
        _ bytes: [UInt8],
        handler: (Int, Int, UInt64, [UInt8]) -> Void
    ) throws {
        var index = 0
        while index < bytes.count {
            let key = try readVarint(bytes, &index)
            let field = Int(key >> 3)
            let wire = Int(key & 0x07)
            guard field > 0 else { throw ProtoError.invalidField }

            switch wire {
            case 0:
                let value = try readVarint(bytes, &index)
                handler(field, wire, value, [])
            case 2:
                let length = try readVarint(bytes, &index)
                guard length <= UInt64(bytes.count - index) else { throw ProtoError.truncated }
                let start = index
                index += Int(length)
                handler(field, wire, 0, Array(bytes[start ..< index]))
            case 1:
                guard bytes.count - index >= 8 else { throw ProtoError.truncated }
                index += 8
            case 5:
                guard bytes.count - index >= 4 else { throw ProtoError.truncated }
                index += 4
            default:
                throw ProtoError.unsupportedWire(wire)
            }
        }
    }

    private static func readVarint(_ bytes: [UInt8], _ index: inout Int) throws -> UInt64 {
        var result: UInt64 = 0
        var shift: UInt64 = 0
        while index < bytes.count && shift < 64 {
            let byte = bytes[index]
            index += 1
            result |= UInt64(byte & 0x7F) << shift
            if byte & 0x80 == 0 { return result }
            shift += 7
        }
        throw ProtoError.truncated
    }
}
