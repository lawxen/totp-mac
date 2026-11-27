import Foundation
import Testing
@testable import TotpCore

struct TOTPTests {
    @Test func rfc6238Vectors() throws {
        let cases: [(secret: String, algorithm: String, time: TimeInterval, expected: String)] = [
            ("12345678901234567890", "SHA1", 59, "94287082"),
            ("12345678901234567890", "SHA1", 1_111_111_109, "07081804"),
            ("12345678901234567890", "SHA1", 1_111_111_111, "14050471"),
            ("12345678901234567890", "SHA1", 1_234_567_890, "89005924"),
            ("12345678901234567890", "SHA1", 2_000_000_000, "69279037"),
            ("12345678901234567890", "SHA1", 20_000_000_000, "65353130"),
            ("12345678901234567890123456789012", "SHA256", 59, "46119246"),
            ("1234567890123456789012345678901234567890123456789012345678901234", "SHA512", 59, "90693936")
        ]
        for item in cases {
            let secret = Base32.encode(Data(item.secret.utf8))
            let result = try TOTP.generate(
                secret: secret,
                algorithm: item.algorithm,
                digits: 8,
                period: 30,
                date: Date(timeIntervalSince1970: item.time)
            )
            #expect(result.code == item.expected, "\(item.algorithm) at \(item.time)")
        }
    }

    @Test func sixDigitIsSuffixOfEightDigit() throws {
        let secret = Base32.encode(Data("12345678901234567890".utf8))
        let result = try TOTP.generate(
            secret: secret,
            algorithm: "SHA1",
            digits: 6,
            period: 30,
            date: Date(timeIntervalSince1970: 59)
        )
        #expect(result.code == "287082")
    }

    @Test func remaining() throws {
        let secret = Base32.encode(Data("12345678901234567890".utf8))
        let at59 = try TOTP.generate(secret: secret, date: Date(timeIntervalSince1970: 59))
        #expect(at59.remaining == 1)
        let at60 = try TOTP.generate(secret: secret, date: Date(timeIntervalSince1970: 60))
        #expect(at60.remaining == 30)
    }

    @Test func base32RoundTrip() {
        let original = Data("Hello, totp! 1234567890".utf8)
        let encoded = Base32.encode(original)
        #expect(Base32.decode(encoded) == original)
        #expect(
            Base32.decode("jbsw y3dp ehpk 3pxp")
                == Data([0x48, 0x65, 0x6C, 0x6C, 0x6F, 0x21, 0xDE, 0xAD, 0xBE, 0xEF])
        )
    }

    @Test func secretNormalization() throws {
        let secret = "gezd gnbv gy3t qojq gezd gnbv gy3t qojq"
        let result = try TOTP.generate(
            secret: secret,
            algorithm: "SHA1",
            digits: 8,
            period: 30,
            date: Date(timeIntervalSince1970: 59)
        )
        #expect(result.code == "94287082")
    }

    @Test func formatting() {
        #expect(TOTP.format("123456") == "123 456")
        #expect(TOTP.format("12345678") == "1234 5678")
    }

    @Test func invalidInputs() {
        #expect(throws: TOTPError.self) {
            try TOTP.generate(secret: "not base32 at all!", digits: 6)
        }
        #expect(throws: TOTPError.self) {
            try TOTP.generate(secret: "JBSWY3DP", digits: 3)
        }
    }
}
