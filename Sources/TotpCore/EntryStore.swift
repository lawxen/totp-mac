import Combine
import Foundation

public enum StoreError: LocalizedError, Equatable {
    case duplicate
    case notFound

    public var errorDescription: String? {
        switch self {
        case .duplicate:
            return L10n.t("已存在相同的验证码")
        case .notFound:
            return L10n.t("验证码不存在")
        }
    }
}

public struct ImportSummary: Equatable {
    public var imported: Int
    public var skipped: Int
    public var errors: [String]
    /// Subset of `skipped` that was skipped because the entry already exists.
    public var duplicateSkipped: Int

    public init(
        imported: Int = 0,
        skipped: Int = 0,
        errors: [String] = [],
        duplicateSkipped: Int = 0
    ) {
        self.imported = imported
        self.skipped = skipped
        self.errors = errors
        self.duplicateSkipped = duplicateSkipped
    }

    public var isEmpty: Bool {
        imported == 0 && skipped == 0 && errors.isEmpty
    }
}

public final class EntryStore: ObservableObject {
    @Published public private(set) var entries: [Entry] = []
    public let fileURL: URL

    private let fileManager = FileManager.default
    private let readOnly: Bool
    private let saveQueue = DispatchQueue(label: "com.lawxen.totp.store-save")

    public static var defaultFileURL: URL {
        defaultSupportDirectory
            .appendingPathComponent("totp", isDirectory: true)
            .appendingPathComponent("entries.json")
    }

    private static var defaultSupportDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory())
                .appendingPathComponent("Library/Application Support", isDirectory: true)
    }

    public init(fileURL: URL? = nil, readOnly: Bool = false) {
        let usesDefaultLocation = fileURL == nil
        self.fileURL = fileURL ?? EntryStore.defaultFileURL
        self.readOnly = readOnly
        if usesDefaultLocation && !readOnly {
            migrateLegacyStoreIfNeeded()
        }
        load()
    }

    /// The first release was called Kelpfish. Keep its codes when this app is
    /// launched for the first time after the rename.
    private func migrateLegacyStoreIfNeeded() {
        guard !fileManager.fileExists(atPath: fileURL.path) else { return }
        let legacyURL = EntryStore.defaultSupportDirectory
            .appendingPathComponent("Kelpfish", isDirectory: true)
            .appendingPathComponent("entries.json")
        EntryStore.migrateLegacyStore(from: legacyURL, to: fileURL)
    }

    static func migrateLegacyStore(from legacyURL: URL, to fileURL: URL) {
        let fileManager = FileManager.default
        guard !fileManager.fileExists(atPath: fileURL.path),
              fileManager.fileExists(atPath: legacyURL.path) else {
            return
        }
        do {
            try prepareDirectory(fileURL.deletingLastPathComponent())
            let data = try Data(contentsOf: legacyURL)
            try SecureFile.write(data, to: fileURL)
            NSLog("totp: migrated entries from \(legacyURL.path)")
        } catch {
            NSLog("totp: could not migrate legacy entries: \(error.localizedDescription)")
        }
    }

    public var dataDirectory: URL {
        fileURL.deletingLastPathComponent()
    }

    /// Creates the data directory with `0700` permissions if needed and
    /// tightens an existing directory's permissions.
    public func ensureDataDirectory() {
        do {
            try EntryStore.prepareDirectory(dataDirectory)
        } catch {
            NSLog("totp: could not prepare data directory: \(error.localizedDescription)")
        }
    }

    public func entry(id: String) -> Entry? {
        entries.first(where: { $0.id == id })
    }

    // MARK: - Mutations

    @discardableResult
    public func add(
        issuer: String,
        account: String,
        secret: String,
        algorithm: String = "SHA1",
        digits: Int = 6,
        period: Int = 30
    ) throws -> Entry {
        let key = try TOTPKey(
            secret: secret,
            algorithm: algorithm,
            digits: digits,
            period: period
        )

        let entry = Entry(
            issuer: issuer.trimmingCharacters(in: .whitespacesAndNewlines),
            account: account.trimmingCharacters(in: .whitespacesAndNewlines),
            secret: key.secret,
            algorithm: key.algorithm,
            digits: key.digits,
            period: key.period,
            createdAt: Int64(Date().timeIntervalSince1970)
        )
        if entries.contains(where: { $0.duplicateKey == entry.duplicateKey }) {
            throw StoreError.duplicate
        }

        entries.append(entry)
        do {
            try save()
        } catch {
            entries.removeLast()
            throw error
        }
        entries = sorted(entries)
        return entry
    }

    public func update(id: String, issuer: String, account: String) throws {
        guard let index = entries.firstIndex(where: { $0.id == id }) else {
            throw StoreError.notFound
        }
        let oldEntries = entries
        entries[index].issuer = issuer.trimmingCharacters(in: .whitespacesAndNewlines)
        entries[index].account = account.trimmingCharacters(in: .whitespacesAndNewlines)
        entries = sorted(entries)
        do {
            try save()
        } catch {
            entries = oldEntries
            throw error
        }
    }

    public func delete(id: String) throws {
        guard let index = entries.firstIndex(where: { $0.id == id }) else {
            throw StoreError.notFound
        }
        let removed = entries.remove(at: index)
        do {
            try save()
        } catch {
            entries.insert(removed, at: index)
            throw error
        }
    }

    public func touch(id: String) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[index].lastUsedAt = Int64(Date().timeIntervalSince1970)
        entries[index].useCount += 1
        entries = sorted(entries)
        let snapshot = entries
        let directory = dataDirectory
        let fileURL = self.fileURL
        saveQueue.async { [weak self] in
            guard let self else { return }
            do {
                // Usage updates are non-critical: never recreate a directory
                // that was intentionally removed.
                guard FileManager.default.fileExists(atPath: directory.path) else { return }
                let data = try self.encoded(snapshot)
                try SecureFile.write(data, to: fileURL)
            } catch {
                NSLog("totp: failed to save usage: \(error.localizedDescription)")
            }
        }
    }

    public func importText(_ text: String) throws -> ImportSummary {
        let parsed = ImportParser.parse(text)
        return try importParsed(parsed)
    }

    public func importPayload(_ payload: String) throws -> ImportSummary {
        try importText(payload)
    }

    private func importParsed(_ parsed: ParsedImport) throws -> ImportSummary {
        var keys = Set(entries.map(\.duplicateKey))
        var pending: [Entry] = []
        var skipped = parsed.skipped
        var duplicates = parsed.duplicates
        var errors = parsed.errors
        let now = Int64(Date().timeIntervalSince1970)

        for item in parsed.entries {
            let entry = Entry(
                issuer: item.issuer.trimmingCharacters(in: .whitespacesAndNewlines),
                account: item.account.trimmingCharacters(in: .whitespacesAndNewlines),
                secret: item.secret,
                algorithm: item.algorithm,
                digits: item.digits,
                period: item.period,
                createdAt: now
            )
            guard let key = try? TOTPKey(
                secret: entry.secret,
                algorithm: entry.algorithm,
                digits: entry.digits,
                period: entry.period
            ) else {
                skipped += 1
                errors.append(L10n.f("「%@」密钥无效，已跳过", entry.title))
                continue
            }
            let duplicateKey = entry.duplicateKey
            if keys.contains(duplicateKey) {
                skipped += 1
                duplicates += 1
                continue
            }
            keys.insert(duplicateKey)
            var stored = entry
            stored.secret = key.secret
            pending.append(stored)
        }

        if !pending.isEmpty {
            let old = entries
            entries.append(contentsOf: pending)
            do {
                try save()
            } catch {
                entries = old
                throw error
            }
            entries = sorted(entries)
        }

        return ImportSummary(
            imported: pending.count,
            skipped: skipped,
            errors: errors,
            duplicateSkipped: duplicates
        )
    }

    // MARK: - Persistence

    private struct DiskData: Codable {
        var version: Int
        var entries: [Entry]
    }

    private func load() {
        guard fileManager.fileExists(atPath: fileURL.path) else {
            entries = []
            return
        }
        do {
            let data = try Data(contentsOf: fileURL)
            let disk = try JSONDecoder().decode(DiskData.self, from: data)
            entries = sorted(disk.entries.map(sanitize))
            if !readOnly {
                tightenPermissions()
            }
        } catch {
            if readOnly {
                NSLog("totp: could not load \(fileURL.path): \(error.localizedDescription)")
                entries = []
                return
            }
            let backup = fileURL.appendingPathExtension(
                "corrupt-\(Int(Date().timeIntervalSince1970))"
            )
            try? fileManager.moveItem(at: fileURL, to: backup)
            NSLog("totp: could not load \(fileURL.path): \(error.localizedDescription). Backup: \(backup.path)")
            entries = []
        }
    }

    private func tightenPermissions() {
        do {
            try fileManager.setAttributes(
                [.posixPermissions: 0o700],
                ofItemAtPath: dataDirectory.path
            )
            try fileManager.setAttributes(
                [.posixPermissions: 0o600],
                ofItemAtPath: fileURL.path
            )
        } catch {
            NSLog("totp: could not tighten data permissions: \(error.localizedDescription)")
        }
    }

    private func encoded(_ entries: [Entry]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(DiskData(version: 1, entries: entries))
    }

    private func save() throws {
        let data = try encoded(entries)
        let directory = dataDirectory
        let fileURL = self.fileURL
        try saveQueue.sync {
            try EntryStore.prepareDirectory(directory)
            try SecureFile.write(data, to: fileURL)
        }
    }

    private static func prepareDirectory(_ directory: URL) throws {
        let fileManager = FileManager.default
        try fileManager.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        try fileManager.setAttributes(
            [.posixPermissions: 0o700],
            ofItemAtPath: directory.path
        )
    }

    private func sanitize(_ entry: Entry) -> Entry {
        var entry = entry
        if entry.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            entry.id = UUID().uuidString.lowercased()
        }
        entry.issuer = entry.issuer.trimmingCharacters(in: .whitespacesAndNewlines)
        entry.account = entry.account.trimmingCharacters(in: .whitespacesAndNewlines)
        if let normalized = Base32.normalize(entry.secret),
           let data = Base32.decode(normalized),
           data.count >= 8 {
            entry.secret = normalized
        }
        entry.algorithm = TOTP.normalizeAlgorithm(entry.algorithm) ?? "SHA1"
        if !(4 ... 10).contains(entry.digits) { entry.digits = 6 }
        if !(5 ... 300).contains(entry.period) { entry.period = 30 }
        if entry.createdAt <= 0 { entry.createdAt = Int64(Date().timeIntervalSince1970) }
        return entry
    }

    private func sorted(_ entries: [Entry]) -> [Entry] {
        entries.sorted { left, right in
            if left.lastUsedAt != right.lastUsedAt {
                return left.lastUsedAt > right.lastUsedAt
            }
            if left.createdAt != right.createdAt {
                return left.createdAt > right.createdAt
            }
            return left.title.localizedStandardCompare(right.title) == .orderedAscending
        }
    }
}
