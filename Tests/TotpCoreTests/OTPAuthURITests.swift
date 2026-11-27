import Foundation
import Testing
@testable import TotpCore

struct OTPAuthURITests {
    @Test func roundTripsNonDefaultSettings() throws {
        let entry = Entry(
            issuer: "My Issuer & Co?",
            account: "alice+tag@example.com",
            secret: "JBSWY3DPEHPK3PXP",
            algorithm: "SHA256",
            digits: 8,
            period: 60
        )
        let uri = OTPAuthURI.make(for: entry)
        #expect(uri.hasPrefix("otpauth://totp/"))
        #expect(!uri.contains(" "))

        let parsed = ImportParser.parse(uri)
        #expect(parsed.errors.isEmpty, "\(parsed.errors)")
        let imported = try #require(parsed.entries.first)
        #expect(imported.issuer == entry.issuer)
        #expect(imported.account == entry.account)
        #expect(imported.secret == entry.secret)
        #expect(imported.algorithm == entry.algorithm)
        #expect(imported.digits == entry.digits)
        #expect(imported.period == entry.period)
    }

    @Test func roundTripsUnicode() throws {
        let entry = Entry(
            issuer: "观测云",
            account: "用户 1",
            secret: "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ"
        )
        let parsed = ImportParser.parse(OTPAuthURI.make(for: entry))
        #expect(parsed.errors.isEmpty, "\(parsed.errors)")
        let imported = try #require(parsed.entries.first)
        #expect(imported.issuer == entry.issuer)
        #expect(imported.account == entry.account)
    }

    @Test func roundTripsWithoutIssuer() throws {
        let entry = Entry(
            issuer: "",
            account: "alice",
            secret: "JBSWY3DPEHPK3PXP"
        )
        let parsed = ImportParser.parse(OTPAuthURI.make(for: entry))
        let imported = try #require(parsed.entries.first)
        #expect(imported.issuer == "")
        #expect(imported.account == "alice")
    }

    @Test func writesExplicitDefaults() {
        let entry = Entry(
            issuer: "Example",
            account: "alice",
            secret: "JBSWY3DPEHPK3PXP"
        )
        let uri = OTPAuthURI.make(for: entry)
        #expect(uri.contains("algorithm=SHA1"))
        #expect(uri.contains("digits=6"))
        #expect(uri.contains("period=30"))
    }

    @Test func normalisesSecret() throws {
        let uri = OTPAuthURI.make(
            issuer: "Example",
            account: "alice",
            secret: "jbsw y3dp ehpk 3pxp"
        )
        let parsed = ImportParser.parse(uri)
        #expect(parsed.entries.first?.secret == "JBSWY3DPEHPK3PXP")
    }

    @Test func makesImportableMultiLineText() throws {
        let entries = [
            Entry(issuer: "GitHub", account: "alice", secret: "JBSWY3DPEHPK3PXP"),
            Entry(issuer: "观测云", account: "bob", secret: "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ")
        ]
        let text = OTPAuthURI.makeText(for: entries)
        #expect(text.hasSuffix("\n"))
        let parsed = ImportParser.parse(text)
        #expect(parsed.errors.isEmpty, "\(parsed.errors)")
        #expect(parsed.entries.count == 2)
        #expect(parsed.entries.map(\.issuer) == ["GitHub", "观测云"])
    }
}
