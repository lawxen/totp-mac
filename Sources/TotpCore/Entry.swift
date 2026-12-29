import Foundation

public struct Entry: Codable, Identifiable, Equatable {
    public var id: String
    public var issuer: String
    public var account: String
    public var secret: String
    public var algorithm: String
    public var digits: Int
    public var period: Int
    public var createdAt: Int64
    public var lastUsedAt: Int64
    public var useCount: Int

    public init(
        id: String = UUID().uuidString.lowercased(),
        issuer: String = "",
        account: String = "",
        secret: String = "",
        algorithm: String = "SHA1",
        digits: Int = 6,
        period: Int = 30,
        createdAt: Int64 = Int64(Date().timeIntervalSince1970),
        lastUsedAt: Int64 = 0,
        useCount: Int = 0
    ) {
        self.id = id
        self.issuer = issuer
        self.account = account
        self.secret = secret
        self.algorithm = algorithm
        self.digits = digits
        self.period = period
        self.createdAt = createdAt
        self.lastUsedAt = lastUsedAt
        self.useCount = useCount
    }

    private enum CodingKeys: String, CodingKey {
        case id, issuer, account, secret, algorithm, digits, period
        case createdAt, lastUsedAt, useCount
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString.lowercased()
        issuer = try container.decodeIfPresent(String.self, forKey: .issuer) ?? ""
        account = try container.decodeIfPresent(String.self, forKey: .account) ?? ""
        secret = try container.decodeIfPresent(String.self, forKey: .secret) ?? ""
        algorithm = try container.decodeIfPresent(String.self, forKey: .algorithm) ?? "SHA1"
        digits = try container.decodeIfPresent(Int.self, forKey: .digits) ?? 6
        period = try container.decodeIfPresent(Int.self, forKey: .period) ?? 30
        createdAt = try container.decodeIfPresent(Int64.self, forKey: .createdAt) ?? Int64(Date().timeIntervalSince1970)
        lastUsedAt = try container.decodeIfPresent(Int64.self, forKey: .lastUsedAt) ?? 0
        useCount = try container.decodeIfPresent(Int.self, forKey: .useCount) ?? 0
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(issuer, forKey: .issuer)
        try container.encode(account, forKey: .account)
        try container.encode(secret, forKey: .secret)
        try container.encode(algorithm, forKey: .algorithm)
        try container.encode(digits, forKey: .digits)
        try container.encode(period, forKey: .period)
        try container.encode(createdAt, forKey: .createdAt)
        try container.encode(lastUsedAt, forKey: .lastUsedAt)
        try container.encode(useCount, forKey: .useCount)
    }

    public var title: String {
        let trimmedIssuer = issuer.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedIssuer.isEmpty { return trimmedIssuer }
        let trimmedAccount = account.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedAccount.isEmpty ? L10n.t("未命名验证码") : trimmedAccount
    }

    public var subtitleText: String {
        issuer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? ""
            : account.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var metadataText: String {
        L10n.f("%@ · %@ 位 · %@ 秒", algorithm, String(digits), String(period))
    }

    public var duplicateKey: String {
        Entry.duplicateKey(
            issuer: issuer,
            account: account,
            secret: secret,
            algorithm: algorithm,
            digits: digits,
            period: period
        )
    }

    public static func duplicateKey(
        issuer: String,
        account: String,
        secret: String,
        algorithm: String,
        digits: Int,
        period: Int
    ) -> String {
        [
            issuer.lowercased(),
            account.lowercased(),
            secret,
            algorithm.uppercased(),
            String(digits),
            String(period)
        ].joined(separator: "\u{0}")
    }

    public func matches(_ rawQuery: String) -> Bool {
        let value = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return true }
        return issuer.localizedCaseInsensitiveContains(value)
            || account.localizedCaseInsensitiveContains(value)
            || title.localizedCaseInsensitiveContains(value)
    }

    public var currentCode: TOTPResult? {
        try? TOTP.generate(
            secret: secret,
            algorithm: algorithm,
            digits: digits,
            period: period
        )
    }

    public func code(at date: Date) -> TOTPResult? {
        try? TOTP.generate(
            secret: secret,
            algorithm: algorithm,
            digits: digits,
            period: period,
            date: date
        )
    }
}
