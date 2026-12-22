import Foundation

/// Marks a folder as in use for as long as this object exists. The system drops the mark when the app quits or
/// crashes, so it never goes stale, and other running copies of the app see it too.
final class FolderLock: Sendable {
    enum Mode {
        /// Several holders at once.
        case shared
        /// Only if nobody else holds the folder.
        case exclusive
    }

    private let descriptor: Int32

    /// Fails if the folder is missing, is a link, is in use, or its volume has no locks.
    init?(_ folder: URL, _ mode: Mode) {
        let descriptor = open(folder.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard descriptor >= 0 else { return nil }
        let operation = switch mode {
        case .shared: LOCK_SH
        case .exclusive: LOCK_EX
        }
        guard flock(descriptor, operation | LOCK_NB) == 0 else {
            close(descriptor)
            return nil
        }
        self.descriptor = descriptor
    }

    /// Creates a temporary folder that `MediaStore.removeLeftovers` keeps. If another copy of the app cleans it up
    /// before it is locked, this tries again.
    static func creating(_ folder: URL) throws -> FolderLock {
        for _ in 0..<5 {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if let lock = FolderLock(folder, .shared), FileManager.default.fileExists(atPath: folder.path) {
                return lock
            }
        }
        throw CocoaError(.fileWriteUnknown)
    }

    deinit {
        close(descriptor)
    }
}
