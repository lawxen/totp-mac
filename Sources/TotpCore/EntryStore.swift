import Combine
import Foundation

public enum StoreError: LocalizedError, Equatable {
    case duplicate
    case notFound

    public var errorDescription: String? {
        switch self {
        case .duplicate:
            return "已存在相同的验证码"
        case .notFound:
            return "验证码不存在"
        }
    }
}

public struct ImportSummary: Equatable {
    public var imported: Int
    public var skipped: Int
    public var errors: [String]

    public init(imported: Int = 0, skipped: Int = 0, errors: [String] = []) {
        self.imported = imported
        self.skipped = skipped
        self.errors = errors
    }

    public var isEmpty: Bool {
        imported == 0 && skipped == 0 && errors.isEmpty
    }
}

public final class EntryStore: ObservableObject {
    @Published public private(set) var entries: [Entry] = []
    public let fileURL: URL

    private let fileManager = FileManager.default

    public static var defaultFileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory())
                .appendingPathComponent("Library/Application Support", isDirectory: true)
        return base
            .appendingPathComponent("totp", isDirectory: true)
            .appendingPathComponent("entries.json")
    }

    public init(fileURL: URL? = nil) {
        let usesDefaultLocation = fileURL == nil
        self.fileURL = fileURL ?? EntryStore.defaultFileURL
        if usesDefaultLocation {
            migrateLegacyStoreIfNeeded()
        }
        load()
    }

    /// The first release was called Kelpfish. Keep its codes when this app is
    /// launched for the first time after the rename.
    private func migrateLegacyStoreIfNeeded() {
        guard !fileManager.fileExists(atPath: fileURL.path) else { return }
        let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory())
                .appendingPathComponent("Library/Application Support", isDirectory: true)
        let legacyURL = support
            .appendingPathComponent("Kelpfish", isDirectory: true)
            .appendingPathComponent("entries.json")
        guard fileManager.fileExists(atPath: legacyURL.path) else { return }

        do {
            try fileManager.createDirectory(
                at: dataDirectory,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
            try fileManager.copyItem(at: legacyURL, to: fileURL)
            try? fileManager.setAttributes(
                [.posixPermissions: 0o600],
                ofItemAtPath: fileURL.path
            )
            NSLog("totp: migrated entries from \(legacyURL.path)")
        } catch {
            NSLog("totp: could not migrate legacy entries: \(error.localizedDescription)")
        }
    }

    public var dataDirectory: URL {
        fileURL.deletingLastPathComponent()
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
        guard let normalizedSecret = Base32.normalize(secret),
              let keyData = Base32.decode(normalizedSecret),
              keyData.count >= 8 else {
            throw TOTPError.invalidSecret
        }
        guard let normalizedAlgorithm = TOTP.normalizeAlgorithm(algorithm) else {
            throw TOTPError.unsupportedAlgorithm(algorithm)
        }
        _ = try TOTP.generate(
            secret: normalizedSecret,
            algorithm: normalizedAlgorithm,
            digits: digits,
            period: period
        )

        let entry = Entry(
            issuer: issuer.trimmingCharacters(in: .whitespacesAndNewlines),
            account: account.trimmingCharacters(in: .whitespacesAndNewlines),
            secret: normalizedSecret,
            algorithm: normalizedAlgorithm,
            digits: digits,
            period: period,
            createdAt: Int64(Date().timeIntervalSince1970)
        )
        if entries.contains(where: { entryKey($0) == entryKey(entry) }) {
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
        let old = entries[index]
        entries[index].issuer = issuer.trimmingCharacters(in: .whitespacesAndNewlines)
        entries[index].account = account.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            try save()
        } catch {
            entries[index] = old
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
        do {
            try save()
        } catch {
            NSLog("totp: failed to save usage: \(error.localizedDescription)")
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
        var keys = Set(entries.map(entryKey))
        var pending: [Entry] = []
        var skipped = parsed.skipped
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
            guard (try? TOTP.generate(
                secret: entry.secret,
                algorithm: entry.algorithm,
                digits: entry.digits,
                period: entry.period
            )) != nil else {
                skipped += 1
                errors.append("「\(entry.title)」密钥无效，已跳过")
                continue
            }
            let key = entryKey(entry)
            if keys.contains(key) {
                skipped += 1
                continue
            }
            keys.insert(key)
            pending.append(entry)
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
            errors: errors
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
            try? fileManager.setAttributes(
                [.posixPermissions: 0o600],
                ofItemAtPath: fileURL.path
            )
        } catch {
            let backup = fileURL.appendingPathExtension(
                "corrupt-\(Int(Date().timeIntervalSince1970))"
            )
            try? fileManager.moveItem(at: fileURL, to: backup)
            NSLog("totp: could not load \(fileURL.path): \(error.localizedDescription). Backup: \(backup.path)")
            entries = []
        }
    }

    private func save() throws {
        let directory = dataDirectory
        try fileManager.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        try? fileManager.setAttributes(
            [.posixPermissions: 0o700],
            ofItemAtPath: directory.path
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(DiskData(version: 1, entries: entries))
        try data.write(to: fileURL, options: [.atomic])
        try? fileManager.setAttributes(
            [.posixPermissions: 0o600],
            ofItemAtPath: fileURL.path
        )
    }

    private func sanitize(_ entry: Entry) -> Entry {
        var entry = entry
        if entry.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            entry.id = UUID().uuidString.lowercased()
        }
        entry.issuer = entry.issuer.trimmingCharacters(in: .whitespacesAndNewlines)
        entry.account = entry.account.trimmingCharacters(in: .whitespacesAndNewlines)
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

    private func entryKey(_ entry: Entry) -> String {
        [
            entry.issuer.lowercased(),
            entry.account.lowercased(),
            entry.secret,
            entry.algorithm.uppercased(),
            String(entry.digits),
            String(entry.period)
        ].joined(separator: "\u{0}")
    }
}
