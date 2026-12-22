import Foundation

public enum ImportTarget: Equatable, Sendable {
    /// Fills or replaces this frame. If it no longer exists, this is the same as `page`.
    case frame(Frame.ID)
    /// Fills the page, or its empty frames if it has been changed.
    case page
}

public enum ImportError: Error, Equatable {
    case unsupportedFormat
    /// A clip that is neither H.264 nor HEVC.
    case unsupportedCodec
    case unreadableFile
    case downloadFailed
    case downloadCancelled
}

public struct ImportFailure: Sendable {
    public let fileName: String
    public let error: any Error
}

extension Editor {
    /// Adds the files as one undo step, by the drop rules of `Project.add`. Of a Live Photo's two files, only the
    /// still is used. Returns the files that failed.
    public func importMedia(from urls: [URL], onto target: ImportTarget) async -> [ImportFailure] {
        var files: [ImportedFile] = []
        for url in await LivePhoto.withoutMovies(urls) {
            files.append(ImportedFile(name: url.lastPathComponent, media: await addToStore(url)))
        }
        return place(files, onto: target)
    }

    private func addToStore(_ url: URL) async -> Result<Media, any Error> {
        do {
            return .success(try await mediaStore.addMedia(from: url))
        } catch {
            return .failure(error)
        }
    }

    private func place(_ files: [ImportedFile], onto target: ImportTarget) -> [ImportFailure] {
        var media: [Media] = []
        var failures: [ImportFailure] = []
        for file in files {
            switch file.media {
            case .success(let added): media.append(added)
            case .failure(let error): failures.append(ImportFailure(fileName: file.name, error: error))
            }
        }
        if !media.isEmpty {
            endGestures()
            perform(.addMedia(media, onto: target))
        }
        return failures
    }
}

private struct ImportedFile {
    let name: String
    let media: Result<Media, any Error>
}

extension Project {
    /// What files dropped at a point on the page go to.
    public func importTarget(at point: CGPoint, fileCount: Int = 1) -> ImportTarget {
        if fileCount > 1, isUntouched { return .page }
        return frame(at: point).map { .frame($0.id) } ?? .page
    }

    /// The frontmost frame at a point on the page. Frames are clipped outside the page, so there is none there.
    public func frame(at point: CGPoint) -> Frame? {
        guard CGRect(origin: .zero, size: pageSize).contains(point) else { return nil }
        return frames.last { $0.rect.contains(point) }
    }
}
