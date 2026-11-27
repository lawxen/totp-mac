import Foundation

public enum OTPAuthURI {
    private static let labelAllowed = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"
    )

    public static func make(for entry: Entry) -> String {
        make(
            issuer: entry.issuer,
            account: entry.account,
            secret: entry.secret,
            algorithm: entry.algorithm,
            digits: entry.digits,
            period: entry.period
        )
    }

    public static func makeText(for entries: [Entry]) -> String {
        let lines = entries.map { make(for: $0) }.filter { !$0.isEmpty }
        guard !lines.isEmpty else { return "" }
        return lines.joined(separator: "\n") + "\n"
    }

    public static func make(
        issuer: String,
        account: String,
        secret: String,
        algorithm: String = "SHA1",
        digits: Int = 6,
        period: Int = 30
    ) -> String {
        let issuer = issuer.trimmingCharacters(in: .whitespacesAndNewlines)
        let account = account.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedSecret = Base32.normalize(secret) ?? secret

        var components = URLComponents()
        components.scheme = "otpauth"
        components.host = "totp"
        components.percentEncodedPath = "/" + label(issuer: issuer, account: account)

        var items: [URLQueryItem] = [
            URLQueryItem(name: "secret", value: normalizedSecret)
        ]
        if !issuer.isEmpty {
            items.append(URLQueryItem(name: "issuer", value: issuer))
        }
        items.append(URLQueryItem(name: "algorithm", value: algorithm.uppercased()))
        items.append(URLQueryItem(name: "digits", value: String(digits)))
        items.append(URLQueryItem(name: "period", value: String(period)))
        components.queryItems = items

        return components.url?.absoluteString ?? ""
    }

    private static func label(issuer: String, account: String) -> String {
        let issuerPart = encodeLabelPart(issuer)
        let accountPart = encodeLabelPart(account)
        switch (issuerPart.isEmpty, accountPart.isEmpty) {
        case (false, false):
            return issuerPart + ":" + accountPart
        case (false, true):
            return issuerPart
        case (true, false):
            return accountPart
        case (true, true):
            return "totp"
        }
    }

    private static func encodeLabelPart(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: labelAllowed) ?? value
    }
}
