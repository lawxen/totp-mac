import Foundation
import Testing
@testable import TotpCore

struct EntryStoreTests {
    @Test func addPersistAndPermissions() throws {
        let (store, fileURL, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }

        let entry = try store.add(issuer: "GitHub", account: "alice", secret: "JBSWY3DPEHPK3PXP")
        #expect(store.entries.count == 1)
        #expect(store.entries.first?.id == entry.id)

        #expect(throws: StoreError.duplicate) {
            try store.add(issuer: "GitHub", account: "alice", secret: "JBSWY3DPEHPK3PXP")
        }

        let reloaded = EntryStore(fileURL: fileURL)
        #expect(reloaded.entries.count == 1)
        #expect(reloaded.entries.first?.id == entry.id)

        let attributes = try FileManager.default.attributesOfItem(atPath: fileURL.path)
        #expect((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o600)
        let directoryAttributes = try FileManager.default.attributesOfItem(atPath: directory.path)
        #expect((directoryAttributes[.posixPermissions] as? NSNumber)?.intValue == 0o700)
    }

    @Test func touchMovesEntryToTop() throws {
        let (store, _, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }

        let first = try store.add(issuer: "A", account: "one", secret: "JBSWY3DPEHPK3PXP")
        let second = try store.add(
            issuer: "B",
            account: "two",
            secret: "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ"
        )
        store.touch(id: second.id)
        #expect(store.entries.first?.id == second.id)
        #expect(store.entries.first?.useCount == 1)
        #expect(store.entries.first?.lastUsedAt != 0)
        #expect(store.entries.contains(where: { $0.id == first.id }))
    }

    @Test func importTextAndDuplicates() throws {
        let (store, _, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }

        let first = try store.importText("JBSWY3DPEHPK3PXP")
        #expect(first.imported == 1)
        #expect(first.skipped == 0)
        #expect(first.errors.isEmpty)

        let second = try store.importText("JBSWY3DPEHPK3PXP")
        #expect(second.imported == 0)
        #expect(second.skipped == 1)
        #expect(second.duplicateSkipped == 1)
        #expect(second.errors.isEmpty)
        #expect(store.entries.count == 1)
    }

    @Test func updateResortsEntries() throws {
        let (store, _, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }

        let summary = try store.importText(
            "otpauth://totp/A:one?secret=JBSWY3DPEHPK3PXP&issuer=A\n" +
            "otpauth://totp/B:two?secret=GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ&issuer=B"
        )
        #expect(summary.imported == 2)
        #expect(store.entries.map(\.issuer) == ["A", "B"])

        let entryA = try #require(store.entries.first(where: { $0.issuer == "A" }))
        try store.update(id: entryA.id, issuer: "Z", account: "one")
        #expect(store.entries.map(\.issuer) == ["B", "Z"])
    }

    @Test func migratesLegacyStore() throws {
        let root = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("totpTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let legacyURL = root
            .appendingPathComponent("Kelpfish", isDirectory: true)
            .appendingPathComponent("entries.json")
        let source = EntryStore(fileURL: legacyURL)
        let entry = try source.add(issuer: "Legacy", account: "user", secret: "JBSWY3DPEHPK3PXP")

        let destURL = root
            .appendingPathComponent("totp", isDirectory: true)
            .appendingPathComponent("entries.json")
        EntryStore.migrateLegacyStore(from: legacyURL, to: destURL)

        #expect(FileManager.default.fileExists(atPath: legacyURL.path))
        let migrated = EntryStore(fileURL: destURL)
        #expect(migrated.entries.count == 1)
        #expect(migrated.entries.first?.id == entry.id)
        let attributes = try FileManager.default.attributesOfItem(atPath: destURL.path)
        #expect((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o600)
        let directoryAttributes = try FileManager.default.attributesOfItem(
            atPath: destURL.deletingLastPathComponent().path
        )
        #expect((directoryAttributes[.posixPermissions] as? NSNumber)?.intValue == 0o700)

        let kept = try migrated.add(
            issuer: "Keep",
            account: "me",
            secret: "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ"
        )
        EntryStore.migrateLegacyStore(from: legacyURL, to: destURL)
        let reloaded = EntryStore(fileURL: destURL)
        #expect(reloaded.entries.count == 2)
        #expect(reloaded.entry(id: kept.id) != nil)
    }

    @Test func updateAndDelete() throws {
        let (store, fileURL, directory) = try makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }

        let entry = try store.add(issuer: "Old", account: "account", secret: "JBSWY3DPEHPK3PXP")
        try store.update(id: entry.id, issuer: "New", account: "person")
        #expect(store.entry(id: entry.id)?.issuer == "New")
        #expect(store.entry(id: entry.id)?.account == "person")

        try store.delete(id: entry.id)
        #expect(store.entries.isEmpty)
        #expect(throws: StoreError.notFound) {
            try store.delete(id: entry.id)
        }

        let reloaded = EntryStore(fileURL: fileURL)
        #expect(reloaded.entries.isEmpty)
    }

    @Test func corruptFileIsBackedUp() throws {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("totpTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let fileURL = directory.appendingPathComponent("entries.json")
        try Data("not json".utf8).write(to: fileURL)

        let store = EntryStore(fileURL: fileURL)
        #expect(store.entries.isEmpty)
        let contents = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        #expect(contents.contains(where: { $0.contains("corrupt") }))
    }

    private func makeStore() throws -> (EntryStore, URL, URL) {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("totpTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let fileURL = directory.appendingPathComponent("entries.json")
        return (EntryStore(fileURL: fileURL), fileURL, directory)
    }
}
