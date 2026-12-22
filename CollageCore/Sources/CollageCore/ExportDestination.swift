import AVFoundation

/// Where the user wants an exported file. Every failure becomes an `ExportError` if there is one for it.
struct ExportDestination: Sendable {
    let url: URL

    /// Runs a whole export. Nothing is written if the file can't be saved, which is better known now than after
    /// minutes of work.
    nonisolated(nonsending) func export(_ work: () async throws -> Void) async throws {
        do {
            try check()
            try await work()
        } catch {
            // Stopping AVFoundation can cause other errors.
            try Task.checkCancellation()
            throw error.isDiskFull ? ExportError.diskFull : error
        }
    }

    /// Puts the finished file into place. `write` must leave the old one as it was if it fails.
    func save(_ write: (URL) throws -> Void) throws {
        do {
            try write(url)
        } catch {
            throw error.isDiskFull ? error : ExportError.destinationNotWritable
        }
    }

    private func check() throws {
        let files = FileManager.default
        guard files.isWritableFile(atPath: url.deletingLastPathComponent().path),
              !files.fileExists(atPath: url.path) || files.isWritableFile(atPath: url.path)
        else { throw ExportError.destinationNotWritable }
    }
}

private extension Error {
    /// AVFoundation, Foundation and the system each have their own error for it, and can wrap one in another.
    var isDiskFull: Bool {
        switch self {
        case AVError.diskFull, CocoaError.fileWriteOutOfSpace, POSIXError.ENOSPC: true
        default: ((self as NSError).userInfo[NSUnderlyingErrorKey] as? any Error)?.isDiskFull ?? false
        }
    }
}
