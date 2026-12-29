import Foundation
import Testing
@testable import TotpCore

struct L10nTests {
    @Test func resolvesSystemLanguageAndOverride() {
        #expect(L10n.resolve(selectedRaw: nil, preferredLanguages: ["zh-Hans-CN", "en"]) == .zh)
        #expect(L10n.resolve(selectedRaw: "system", preferredLanguages: ["zh-Hant-TW"]) == .zh)
        #expect(L10n.resolve(selectedRaw: "system", preferredLanguages: ["en-US"]) == .en)
        #expect(L10n.resolve(selectedRaw: nil, preferredLanguages: ["fr-FR"]) == .en)
        #expect(L10n.resolve(selectedRaw: "invalid", preferredLanguages: ["zh-CN"]) == .zh)
        #expect(L10n.resolve(selectedRaw: "en", preferredLanguages: ["zh-CN"]) == .en)
        #expect(L10n.resolve(selectedRaw: "zh", preferredLanguages: ["en-US"]) == .zh)
    }

    @Test func translatesAndFormatsStrings() {
        #expect(L10n.string("导入验证码", language: .en) == "Import Codes")
        #expect(L10n.string("导入验证码", language: .zh) == "导入验证码")
        #expect(L10n.string("missing key", language: .en) == "missing key")
        #expect(
            L10n.format("已导入 %@ 个验证码", language: .en, arguments: ["3"])
                == "Imported 3 verification codes"
        )
        #expect(
            L10n.format("已导入 %@ 个验证码", language: .zh, arguments: ["3"])
                == "已导入 3 个验证码"
        )
        #expect(
            L10n.format("已导入 %@ 个验证码", language: .en, arguments: ["a%@b"])
                == "Imported a%@b verification codes"
        )
    }
}
