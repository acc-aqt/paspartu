import Foundation

public enum ImportTarget: Equatable, Sendable {
    /// Fills this frame, or replaces its media with a single file. If it no longer exists, or several files would
    /// replace its media, this is the same as `page`.
    case frame(Frame.ID)
    /// Fills the page, or its empty frames if it has been changed.
    case page
}

public enum ImportError: Error, Equatable {
    case unsupportedFormat
    case rawPhoto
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
    /// still is used. Returns the files that failed. Cancelling the task adds nothing.
    public func importMedia(from urls: [URL], onto target: ImportTarget) async -> [ImportFailure] {
        await importMedia(from: urls, arrivedWith: [], onto: target)
    }

    /// `failures` are the files of the same drop that never arrived. The result includes them.
    func importMedia(
        from urls: [URL], arrivedWith failures: [ImportFailure], onto target: ImportTarget
    ) async -> [ImportFailure] {
        var files = failures.map { ImportedFile(name: $0.fileName, media: .failure($0.error)) }
        for url in await LivePhoto.withoutMovies(urls) {
            if Task.isCancelled { return [] }
            files.append(ImportedFile(name: url.lastPathComponent, media: await addToStore(url)))
        }
        if Task.isCancelled { return [] }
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
            perform(.addMedia(media, fileCount: files.count, onto: target))
        }
        return failures
    }
}

private struct ImportedFile {
    let name: String
    let media: Result<Media, any Error>
}

extension Project {
    /// What files dropped at a point on the page go to. Several files never replace media.
    public func importTarget(at point: CGPoint, fileCount: Int = 1) -> ImportTarget {
        guard let frame = frame(at: point) else { return .page }
        if fileCount > 1, isUntouched || frame.media != nil { return .page }
        return .frame(frame.id)
    }

    /// The frontmost frame at a point on the page. Frames are clipped outside the page, so there is none there.
    public func frame(at point: CGPoint) -> Frame? {
        guard CGRect(origin: .zero, size: pageSize).contains(point) else { return nil }
        return frames.last { $0.rect.contains(point) }
    }
}
