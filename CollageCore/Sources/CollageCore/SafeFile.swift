import Foundation

/// Creates files that are either complete or absent, even if the app or the Mac stops halfway.
enum SafeFile {
    /// Copies a file without loading it into memory, as an APFS clone where possible.
    static func copy(_ original: URL, to target: URL) throws {
        try create(target) { partial in
            try FileManager.default.copyItem(at: original.resolvingSymlinksInPath(), to: partial)
            // A copy of a locked or read-only original would otherwise be locked too.
            try FileManager.default.setAttributes([.immutable: false], ofItemAtPath: partial.path)
            try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: partial.path)
        }
    }

    /// Replaces the file at `target` if there is one.
    static func write(_ data: Data, to target: URL) throws {
        try create(target) { try data.write(to: $0) }
    }

    private static func create(_ target: URL, fill: (URL) throws -> Void) throws {
        let partial = target.deletingLastPathComponent().appending(path: ".\(target.lastPathComponent).partial")
        try? FileManager.default.removeItem(at: partial)
        do {
            try fill(partial)
            let file = try FileHandle(forReadingFrom: partial)
            defer { try? file.close() }
            try file.synchronize()
            guard rename(partial.path, target.path) == 0 else {
                throw CocoaError(.fileWriteUnknown, userInfo: [
                    NSUnderlyingErrorKey: POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO),
                ])
            }
        } catch {
            try? FileManager.default.removeItem(at: partial)
            throw error
        }
    }
}
