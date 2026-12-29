import Foundation
import Testing
@testable import TotpCore

struct ImportParserTests {
    @Test func otpauthURL() throws {
        let url = "otpauth://totp/Example%3Aalice%40example.com" +
            "?secret=JBSWY3DPEHPK3PXP&issuer=Example&algorithm=SHA256&digits=8&period=60"
        let parsed = ImportParser.parse(url)
        #expect(parsed.errors.isEmpty, "\(parsed.errors)")
        #expect(parsed.entries.count == 1)
        let entry = try #require(parsed.entries.first)
        #expect(entry.issuer == "Example")
        #expect(entry.account == "alice@example.com")
        #expect(entry.secret == "JBSWY3DPEHPK3PXP")
        #expect(entry.algorithm == "SHA256")
        #expect(entry.digits == 8)
        #expect(entry.period == 60)
    }

    @Test func otpauthWithoutIssuerUsesLabelPrefix() throws {
        let url = "otpauth://totp/GitHub:me?secret=JBSWY3DPEHPK3PXP"
        let parsed = ImportParser.parse(url)
        let entry = try #require(parsed.entries.first)
        #expect(entry.issuer == "GitHub")
        #expect(entry.account == "me")
        #expect(entry.algorithm == "SHA1")
        #expect(entry.digits == 6)
        #expect(entry.period == 30)
    }

    @Test func bareSecret() throws {
        let parsed = ImportParser.parse("jbsw y3dp ehpk 3pxp")
        #expect(parsed.errors.isEmpty, "\(parsed.errors)")
        #expect(parsed.entries.count == 1)
        #expect(parsed.entries.first?.secret == "JBSWY3DPEHPK3PXP")
    }

    @Test func googleAuthenticatorMigrationStandardBase64() throws {
        let uri = migrationURI(payload: migrationPayload(params: [sampleParameters()]), urlSafe: false)
        let parsed = ImportParser.parse(uri)
        #expect(parsed.errors.isEmpty, "\(parsed.errors)")
        #expect(parsed.entries.count == 1)
        let entry = try #require(parsed.entries.first)
        #expect(entry.issuer == "Example")
        #expect(entry.account == "alice@example.com")
        #expect(entry.secret == Base32.encode(Data("12345678901234567890".utf8)))
        #expect(entry.algorithm == "SHA1")
        #expect(entry.digits == 6)
        #expect(entry.period == 30)
    }

    @Test func googleAuthenticatorMigrationURLSafeBase64() throws {
        let params = sampleParameters(
            name: "Example:bob@example.com",
            issuer: "Example",
            algorithm: 2,
            digits: 2
        )
        let uri = migrationURI(payload: migrationPayload(params: [params]), urlSafe: true)
        let parsed = ImportParser.parse(uri)
        #expect(parsed.errors.isEmpty, "\(parsed.errors)")
        let entry = try #require(parsed.entries.first)
        #expect(entry.account == "bob@example.com")
        #expect(entry.algorithm == "SHA256")
        #expect(entry.digits == 8)
    }

    @Test func migrationSkipsHOTP() {
        let params = sampleParameters(type: 1)
        let uri = migrationURI(payload: migrationPayload(params: [params]))
        let parsed = ImportParser.parse(uri)
        #expect(parsed.entries.isEmpty)
        #expect(parsed.skipped == 1)
        #expect(!parsed.errors.isEmpty)
    }

    @Test func multipleOtpauthLinesAndDuplicates() {
        let url = "otpauth://totp/Example:alice?secret=JBSWY3DPEHPK3PXP&issuer=Example"
        let parsed = ImportParser.parse("\(url)\n\(url)")
        #expect(parsed.entries.count == 1)
        #expect(parsed.skipped == 1)
        #expect(parsed.duplicates == 1)
        #expect(parsed.errors.isEmpty)
    }

    @Test func errorsDoNotLeakSecrets() {
        let bareSecret = "JBSWY3DPEHPK3PX1"
        let bare = ImportParser.parse(bareSecret)
        #expect(bare.entries.isEmpty)
        #expect(!bare.errors.joined().contains(bareSecret))

        let malformed = ImportParser.parse(
            "otpauth://[::1?secret=JBSWY3DPEHPK3PXP"
        )
        #expect(malformed.entries.isEmpty)
        #expect(!malformed.errors.joined().contains("JBSWY3DPEHPK3PXP"))
    }

    @Test func unrecognisedInput() {
        let parsed = ImportParser.parse("hello world")
        #expect(parsed.entries.isEmpty)
        #expect(!parsed.errors.isEmpty)
    }

    @Test func hotpLinkRejected() {
        let parsed = ImportParser.parse(
            "otpauth://hotp/Example:alice?secret=JBSWY3DPEHPK3PXP&counter=1"
        )
        #expect(parsed.entries.isEmpty)
        #expect(parsed.errors.first?.contains("HOTP") ?? false)
    }

    // MARK: - Helpers

    private func sampleParameters(
        secret: String = "12345678901234567890",
        name: String = "alice@example.com",
        issuer: String = "Example",
        algorithm: UInt64 = 1,
        digits: UInt64 = 1,
        type: UInt64 = 2
    ) -> [UInt8] {
        var fields: [UInt8] = []
        fields += protoBytes(1, Array(secret.utf8))
        fields += protoString(2, name)
        fields += protoString(3, issuer)
        fields += protoVarint(4, algorithm)
        fields += protoVarint(5, digits)
        fields += protoVarint(6, type)
        return fields
    }

    private func migrationPayload(params: [[UInt8]]) -> [UInt8] {
        var outer: [UInt8] = []
        for param in params {
            outer += protoBytes(1, param)
        }
        outer += protoVarint(2, 1)
        outer += protoVarint(3, UInt64(params.count))
        outer += protoVarint(4, 0)
        outer += protoVarint(5, 98765)
        return outer
    }

    private func migrationURI(payload: [UInt8], urlSafe: Bool = false) -> String {
        var encoded = Data(payload).base64EncodedString()
        if urlSafe {
            encoded = encoded
                .replacingOccurrences(of: "+", with: "-")
                .replacingOccurrences(of: "/", with: "_")
        }
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        let escaped = encoded.addingPercentEncoding(withAllowedCharacters: allowed) ?? encoded
        return "otpauth-migration://offline?data=\(escaped)"
    }

    private func varint(_ value: UInt64) -> [UInt8] {
        var value = value
        var bytes: [UInt8] = []
        repeat {
            var byte = UInt8(value & 0x7F)
            value >>= 7
            if value != 0 { byte |= 0x80 }
            bytes.append(byte)
        } while value != 0
        return bytes
    }

    private func protoVarint(_ field: Int, _ value: UInt64) -> [UInt8] {
        varint(UInt64((field << 3) | 0)) + varint(value)
    }

    private func protoBytes(_ field: Int, _ bytes: [UInt8]) -> [UInt8] {
        varint(UInt64((field << 3) | 2)) + varint(UInt64(bytes.count)) + bytes
    }

    private func protoString(_ field: Int, _ string: String) -> [UInt8] {
        protoBytes(field, Array(string.utf8))
    }
}
