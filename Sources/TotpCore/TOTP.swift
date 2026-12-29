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
            return L10n.t("密钥不是有效的 Base32 字符串")
        case .secretTooShort:
            return L10n.t("密钥太短，至少需要 8 字节")
        case .unsupportedAlgorithm(let algorithm):
            return L10n.f("不支持的算法 %@", algorithm)
        case .invalidDigits:
            return L10n.t("位数必须在 4 到 10 之间")
        case .invalidPeriod:
            return L10n.t("周期必须在 5 到 300 秒之间")
        }
    }
}

/// A validated, pre-decoded TOTP configuration. Creating it once per entry
/// avoids re-normalizing and Base32-decoding the secret on every refresh.
public struct TOTPKey {
    public let secret: String
    public let algorithm: String
    public let digits: Int
    public let period: Int
    private let key: SymmetricKey

    public init(
        secret: String,
        algorithm: String = "SHA1",
        digits: Int = 6,
        period: Int = 30
    ) throws {
        guard (4 ... 10).contains(digits) else { throw TOTPError.invalidDigits }
        guard (5 ... 300).contains(period) else { throw TOTPError.invalidPeriod }
        guard let normalized = Base32.normalize(secret),
              let keyData = Base32.decode(normalized) else {
            throw TOTPError.invalidSecret
        }
        guard keyData.count >= 8 else { throw TOTPError.secretTooShort }
        guard let algorithmName = TOTP.normalizeAlgorithm(algorithm) else {
            throw TOTPError.unsupportedAlgorithm(algorithm)
        }

        self.secret = normalized
        self.algorithm = algorithmName
        self.digits = digits
        self.period = period
        self.key = SymmetricKey(data: keyData)
    }

    /// Seconds since epoch clamped to non-negative values.
    private func seconds(at date: Date) -> Int64 {
        let value = date.timeIntervalSince1970
        guard value.isFinite, value > 0 else { return 0 }
        return Int64(min(value, 1e18))
    }

    public func counter(at date: Date = Date()) -> UInt64 {
        UInt64(seconds(at: date)) / UInt64(period)
    }

    public func remaining(at date: Date = Date()) -> Int {
        let period64 = Int64(period)
        let remaining = period - Int(seconds(at: date) % period64)
        return remaining <= 0 ? period : remaining
    }

    public func code(at date: Date = Date()) -> String {
        let counter = counter(at: date)
        var bigEndianCounter = counter.bigEndian
        let message = withUnsafeBytes(of: &bigEndianCounter) { Data($0) }

        let digest: [UInt8]
        switch algorithm {
        case "SHA1":
            digest = Array(HMAC<Insecure.SHA1>.authenticationCode(for: message, using: key))
        case "SHA256":
            digest = Array(HMAC<SHA256>.authenticationCode(for: message, using: key))
        default:
            digest = Array(HMAC<SHA512>.authenticationCode(for: message, using: key))
        }

        let offset = Int(digest[digest.count - 1] & 0x0F)
        let binary = (UInt32(digest[offset] & 0x7F) << 24)
            | (UInt32(digest[offset + 1]) << 16)
            | (UInt32(digest[offset + 2]) << 8)
            | UInt32(digest[offset + 3])
        let modulus = TOTP.powerOfTen(digits)
        let codeValue = UInt64(binary) % modulus
        return String(format: "%0\(digits)llu", codeValue)
    }

    public func generate(at date: Date = Date()) -> TOTPResult {
        TOTPResult(
            code: code(at: date),
            remaining: remaining(at: date),
            period: period,
            digits: digits
        )
    }
}

/// Caches the HMAC result for the current time step so that per-second UI
/// updates only recalculate the remaining seconds.
public final class TOTPCodeCache {
    private let key: TOTPKey?
    private var lastCounter: UInt64?
    private var lastCode: String?

    public init(entry: Entry) {
        self.key = try? TOTPKey(
            secret: entry.secret,
            algorithm: entry.algorithm,
            digits: entry.digits,
            period: entry.period
        )
    }

    public init(key: TOTPKey) {
        self.key = key
    }

    public var isValid: Bool {
        key != nil
    }

    public func result(at date: Date) -> TOTPResult? {
        guard let key else { return nil }
        let counter = key.counter(at: date)
        let code: String
        if counter == lastCounter, let cached = lastCode {
            code = cached
        } else {
            code = key.code(at: date)
            lastCounter = counter
            lastCode = code
        }
        return TOTPResult(
            code: code,
            remaining: key.remaining(at: date),
            period: key.period,
            digits: key.digits
        )
    }
}

public enum TOTP {
    fileprivate static let powersOfTen: [UInt64] = [
        1, 10, 100, 1_000, 10_000, 100_000, 1_000_000,
        10_000_000, 100_000_000, 1_000_000_000, 10_000_000_000
    ]

    fileprivate static func powerOfTen(_ digits: Int) -> UInt64 {
        powersOfTen[min(max(digits, 0), powersOfTen.count - 1)]
    }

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
        let key = try TOTPKey(
            secret: secret,
            algorithm: algorithm,
            digits: digits,
            period: period
        )
        return key.generate(at: date)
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
