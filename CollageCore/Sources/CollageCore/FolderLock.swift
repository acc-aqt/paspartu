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

    deinit {
        close(descriptor)
    }
}
