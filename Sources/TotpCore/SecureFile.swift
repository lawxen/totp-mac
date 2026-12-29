import Darwin
import Foundation

/// Writes a file atomically while keeping it owner-only for its entire
/// lifetime (no window where the temp or destination file is world-readable).
public enum SecureFile {
    public static func write(_ data: Data, to url: URL, permissions: Int = 0o600) throws {
        let directory = url.deletingLastPathComponent()
        let tempURL = directory.appendingPathComponent(
            ".\(url.lastPathComponent).tmp-\(UUID().uuidString)"
        )
        let descriptor = Darwin.open(
            tempURL.path,
            O_WRONLY | O_CREAT | O_EXCL,
            mode_t(permissions)
        )
        guard descriptor >= 0 else { throw posixError() }

        var descriptorClosed = false
        defer {
            if !descriptorClosed {
                Darwin.close(descriptor)
            }
            Darwin.unlink(tempURL.path)
        }

        try writeAll(data, to: descriptor)
        if Darwin.fchmod(descriptor, mode_t(permissions)) != 0 {
            throw posixError()
        }
        if Darwin.fsync(descriptor) != 0 {
            throw posixError()
        }
        descriptorClosed = true
        if Darwin.close(descriptor) != 0 {
            throw posixError()
        }
        if Darwin.rename(tempURL.path, url.path) != 0 {
            throw posixError()
        }
    }

    private static func writeAll(_ data: Data, to descriptor: Int32) throws {
        try data.withUnsafeBytes { raw in
            guard let base = raw.bindMemory(to: UInt8.self).baseAddress else { return }
            var offset = 0
            while offset < raw.count {
                let written = Darwin.write(
                    descriptor,
                    base.advanced(by: offset),
                    raw.count - offset
                )
                if written < 0 {
                    if errno == EINTR { continue }
                    throw posixError()
                }
                offset += written
            }
        }
    }

    private static func posixError() -> Error {
        POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
}
