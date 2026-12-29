import Foundation
import Testing
@testable import TotpCore

struct CLITests {
    @Test func recognizesCLICommandsOnly() {
        #expect(TotpCLI.shouldHandle(["code"]))
        #expect(TotpCLI.shouldHandle(["list", "GitHub"]))
        #expect(TotpCLI.shouldHandle(["help"]))
        #expect(!TotpCLI.shouldHandle([]))
        #expect(!TotpCLI.shouldHandle(["--manage"]))
        #expect(!TotpCLI.shouldHandle(["--popover"]))
        #expect(!TotpCLI.shouldHandle(["--data", "/tmp/entries.json", "--manage"]))
    }

    @Test func printsCodeForSingleMatch() throws {
        let (store, fileURL, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let entry = try store.add(issuer: "GitHub", account: "alice", secret: "JBSWY3DPEHPK3PXP")
        let now = Date(timeIntervalSince1970: 1_234_567_890)
        let expected = try #require(entry.code(at: now)).code

        let output = TotpCLI.run(
            arguments: ["code", "GitHub", "--data", fileURL.path],
            now: now
        )
        #expect(output.exitCode == 0)
        #expect(output.standardOutput == expected + "\n")
        #expect(output.standardError.isEmpty)
    }

    @Test func rejectsAmbiguousQueryWithoutLeakingSecrets() throws {
        let (store, fileURL, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        try store.add(issuer: "GitHub", account: "alice", secret: "JBSWY3DPEHPK3PXP")
        try store.add(
            issuer: "GitHub",
            account: "bob",
            secret: "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ"
        )
        let now = Date(timeIntervalSince1970: 30)

        let ambiguous = TotpCLI.run(
            arguments: ["code", "GitHub", "--data", fileURL.path],
            now: now
        )
        #expect(ambiguous.exitCode == 1)
        #expect(ambiguous.standardOutput.isEmpty)
        #expect(ambiguous.standardError.contains("GitHub (alice)"))
        #expect(ambiguous.standardError.contains("GitHub (bob)"))
        #expect(!ambiguous.standardError.contains("JBSWY3DPEHPK3PXP"))

        let exact = TotpCLI.run(
            arguments: ["code", "alice", "--data", fileURL.path],
            now: now
        )
        #expect(exact.exitCode == 0)
    }

    @Test func listsAllCodesAsTSV() throws {
        let (store, fileURL, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = try store.add(issuer: "GitHub", account: "alice", secret: "JBSWY3DPEHPK3PXP")
        let second = try store.add(
            issuer: "Example",
            account: "bob",
            secret: "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ"
        )
        let now = Date(timeIntervalSince1970: 1_111_111_111)

        let output = TotpCLI.run(
            arguments: ["list", "--data=\(fileURL.path)"],
            now: now
        )
        #expect(output.exitCode == 0)
        let lines = output.standardOutput.split(separator: "\n").map(String.init)
        #expect(lines.count == 2)
        let firstCode = try #require(first.code(at: now)).code
        let secondCode = try #require(second.code(at: now)).code
        #expect(output.standardOutput.contains("GitHub\talice\t\(firstCode)"))
        #expect(output.standardOutput.contains("Example\tbob\t\(secondCode)"))
    }

    @Test func reportsMissingEntryAndUsageErrors() throws {
        let (store, fileURL, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        try store.add(issuer: "GitHub", account: "alice", secret: "JBSWY3DPEHPK3PXP")

        let missing = TotpCLI.run(
            arguments: ["code", "nope", "--data", fileURL.path]
        )
        #expect(missing.exitCode == 1)
        #expect(!missing.standardError.isEmpty)
        #expect(!missing.standardError.contains("JBSWY3DPEHPK3PXP"))

        let missingValue = TotpCLI.run(arguments: ["code", "--data"])
        #expect(missingValue.exitCode == 2)

        let unknownOption = TotpCLI.run(arguments: ["code", "--unknown"])
        #expect(unknownOption.exitCode == 2)

        let help = TotpCLI.run(arguments: ["help"])
        #expect(help.exitCode == 0)
        #expect(help.standardOutput.contains("totp code"))

        let defaultHelp = TotpCLI.run(arguments: [])
        #expect(defaultHelp.exitCode == 0)
        #expect(defaultHelp.standardOutput.contains("totp code"))
    }

    @Test func loadsReadOnlyWithoutChangingPermissionsOrRenaming() throws {
        let (store, fileURL, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        try store.add(issuer: "GitHub", account: "alice", secret: "JBSWY3DPEHPK3PXP")

        try FileManager.default.setAttributes(
            [.posixPermissions: 0o755],
            ofItemAtPath: directory.path
        )
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o644],
            ofItemAtPath: fileURL.path
        )
        let output = TotpCLI.run(arguments: ["list", "--data", fileURL.path])
        #expect(output.exitCode == 0)
        let dirAttributes = try FileManager.default.attributesOfItem(atPath: directory.path)
        #expect((dirAttributes[.posixPermissions] as? NSNumber)?.intValue == 0o755)
        let fileAttributes = try FileManager.default.attributesOfItem(atPath: fileURL.path)
        #expect((fileAttributes[.posixPermissions] as? NSNumber)?.intValue == 0o644)

        let corruptDir = directory.appendingPathComponent("corrupt", isDirectory: true)
        try FileManager.default.createDirectory(at: corruptDir, withIntermediateDirectories: true)
        let corruptURL = corruptDir.appendingPathComponent("entries.json")
        try Data("not json".utf8).write(to: corruptURL)
        let corruptOutput = TotpCLI.run(arguments: ["list", "--data", corruptURL.path])
        #expect(corruptOutput.exitCode == 1)
        #expect(FileManager.default.fileExists(atPath: corruptURL.path))
        let names = try FileManager.default.contentsOfDirectory(atPath: corruptDir.path)
        #expect(!names.contains(where: { $0.contains("corrupt") }))
    }

    @Test func sanitizesControlCharactersInOutput() throws {
        let (store, fileURL, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        let entry = try store.add(
            issuer: "Git\u{1B}[31mHub\nEvil\tName",
            account: "alice\r\n\u{202E}evil",
            secret: "JBSWY3DPEHPK3PXP"
        )
        let now = Date(timeIntervalSince1970: 30)
        let output = TotpCLI.run(
            arguments: ["list", "--data", fileURL.path],
            now: now
        )
        #expect(output.exitCode == 0)
        #expect(!output.standardOutput.contains("\u{1B}"))
        #expect(!output.standardOutput.contains("\r"))
        #expect(!output.standardOutput.contains("\u{202E}"))
        let lines = output.standardOutput.split(separator: "\n", omittingEmptySubsequences: false)
        #expect(lines.count == 2)
        #expect(lines[0].filter { $0 == "\t" }.count == 2)
        #expect(output.standardOutput.contains("Git [31mHub Evil Name"))
        let code = try #require(entry.code(at: now)).code
        #expect(output.standardOutput.contains("\t\(code)\n"))
    }

    private func makeStore() throws -> (EntryStore, URL, URL) {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("totpTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let fileURL = directory.appendingPathComponent("entries.json")
        return (EntryStore(fileURL: fileURL), fileURL, directory)
    }
}
