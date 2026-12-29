import Foundation
import Testing
@testable import TotpCore

struct SecureFileTests {
    @Test func writesAtomicallyWithOwnerOnlyPermissions() throws {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("totpTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let fileURL = directory.appendingPathComponent("secret.txt")
        try SecureFile.write(Data("first".utf8), to: fileURL)
        #expect(try String(contentsOf: fileURL, encoding: .utf8) == "first")
        let firstAttributes = try FileManager.default.attributesOfItem(atPath: fileURL.path)
        #expect((firstAttributes[.posixPermissions] as? NSNumber)?.intValue == 0o600)

        try SecureFile.write(Data("second".utf8), to: fileURL)
        #expect(try String(contentsOf: fileURL, encoding: .utf8) == "second")
        let secondAttributes = try FileManager.default.attributesOfItem(atPath: fileURL.path)
        #expect((secondAttributes[.posixPermissions] as? NSNumber)?.intValue == 0o600)

        let leftovers = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        #expect(leftovers == ["secret.txt"])
    }
}
