import CryptoKit
import Foundation

public struct TOTPResult: Equatable {
    public let code: String
    public let remaining: Int
    public let period: Int
    public let digits: Int

    public init(code: String, remaining: Int, period: Int, digits: Int) {
        self.code = code
        self.remaining = remaining
        self.period = period
        self.digits = digits
    }
}

public enum TOTPError: LocalizedError, Equatable {
    case invalidSecret
    case secretTooShort
    case unsupportedAlgorithm(String)
    case invalidDigits
    case invalidPeriod

    public var errorDescription: String? {
        switch self {
        case .invalidSecret:
            return "密钥不是有效的 Base32 字符串"
        case .secretTooShort:
            return "密钥太短，至少需要 8 字节"
        case .unsupportedAlgorithm(let algorithm):
            return "不支持的算法 \(algorithm)"
        case .invalidDigits:
            return "位数必须在 4 到 10 之间"
        case .invalidPeriod:
            return "周期必须在 5 到 300 秒之间"
        }
    }
}

public enum TOTP {
    public static func normalizeAlgorithm(_ raw: String) -> String? {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "", "SHA1":
            return "SHA1"
        case "SHA256":
            return "SHA256"
        case "SHA512":
            return "SHA512"
        default:
            return nil
        }
    }

    public static func generate(
        secret: String,
        algorithm: String = "SHA1",
        digits: Int = 6,
        period: Int = 30,
        date: Date = Date()
    ) throws -> TOTPResult {
        guard (4 ... 10).contains(digits) else { throw TOTPError.invalidDigits }
        guard (5 ... 300).contains(period) else { throw TOTPError.invalidPeriod }
        guard let normalized = Base32.normalize(secret), let keyData = Base32.decode(normalized) else {
            throw TOTPError.invalidSecret
        }
        guard keyData.count >= 8 else { throw TOTPError.secretTooShort }
        guard let algorithmName = normalizeAlgorithm(algorithm) else {
            throw TOTPError.unsupportedAlgorithm(algorithm)
        }

        let seconds = Int64(date.timeIntervalSince1970)
        let counter = UInt64(seconds >= 0 ? seconds : 0) / UInt64(period)
        var bigEndianCounter = counter.bigEndian
        let message = withUnsafeBytes(of: &bigEndianCounter) { Data($0) }

        let key = SymmetricKey(data: keyData)
        let digest: [UInt8]
        switch algorithmName {
        case "SHA1":
            digest = Array(HMAC<Insecure.SHA1>.authenticationCode(for: message, using: key))
        case "SHA256":
            digest = Array(HMAC<SHA256>.authenticationCode(for: message, using: key))
        default:
            digest = Array(HMAC<SHA512>.authenticationCode(for: message, using: key))
        }

        let offset = Int(digest[digest.count - 1] & 0x0F)
        guard offset + 4 <= digest.count else { throw TOTPError.invalidSecret }
        let binary = (UInt32(digest[offset] & 0x7F) << 24)
            | (UInt32(digest[offset + 1]) << 16)
            | (UInt32(digest[offset + 2]) << 8)
            | UInt32(digest[offset + 3])
        let modulus = (0 ..< digits).reduce(UInt64(1)) { value, _ in value * 10 }
        let codeValue = UInt64(binary) % modulus
        let code = String(format: "%0\(digits)llu", codeValue)

        var remaining = period - Int(seconds % Int64(period))
        if remaining <= 0 { remaining = period }
        return TOTPResult(code: code, remaining: remaining, period: period, digits: digits)
    }

    public static func format(_ code: String) -> String {
        switch code.count {
        case 6:
            return "\(code.prefix(3)) \(code.suffix(3))"
        case 8:
            return "\(code.prefix(4)) \(code.suffix(4))"
        default:
            guard code.count > 4 else { return code }
            let middle = code.index(code.startIndex, offsetBy: (code.count + 1) / 2)
            return "\(code[..<middle]) \(code[middle...])"
        }
    }
}
