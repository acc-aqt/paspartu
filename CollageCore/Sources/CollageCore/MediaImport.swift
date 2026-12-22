import Foundation

public enum ImportTarget: Equatable, Sendable {
    /// Fills or replaces this frame. If it no longer exists, this is the same as `page`.
    case frame(Frame.ID)
    /// Fills the first empty frame.
    case page
}

public enum ImportError: Error, Equatable {
    case unsupportedFormat
    case unreadableFile
    case noEmptyFrame
    case downloadFailed
    case downloadCancelled
}

public struct ImportFailure: Sendable {
    public let fileName: String
    public let error: any Error
}

extension Editor {
    /// The first file goes to the target and any others to the next empty frames, as one undo step. Returns the files
    /// that failed.
    public func importMedia(from urls: [URL], onto target: ImportTarget) async -> [ImportFailure] {
        var files: [ImportedFile] = []
        for url in urls {
            files.append(ImportedFile(name: url.lastPathComponent, media: await addToStore(url)))
        }
        return place(files, onto: target)
    }

    private func addToStore(_ url: URL) async -> Result<Media, any Error> {
        do {
            return .success(try await mediaStore.addPhoto(from: url))
        } catch {
            return .failure(error)
        }
    }

    private func place(_ files: [ImportedFile], onto target: ImportTarget) -> [ImportFailure] {
        var failures: [ImportFailure] = []
        var actions: [EditAction] = []
        var freeFrames = frameIDs(for: target)
        for file in files {
            do {
                let media = try file.media.get()
                guard !freeFrames.isEmpty else { throw ImportError.noEmptyFrame }
                actions.append(.placeMedia(media, in: freeFrames.removeFirst()))
            } catch {
                failures.append(ImportFailure(fileName: file.name, error: error))
            }
        }
        perform(actions)
        return failures
    }

    /// The frames to fill, in order. The target may have been deleted while its file was being read.
    private func frameIDs(for target: ImportTarget) -> [Frame.ID] {
        let emptyFrames = project.frames.filter { $0.media == nil }.map(\.id)
        guard case .frame(let id) = target, project.frames.contains(where: { $0.id == id }) else { return emptyFrames }
        return [id] + emptyFrames.filter { $0 != id }
    }
}

private struct ImportedFile {
    let name: String
    let media: Result<Media, any Error>
}

extension Project {
    /// What a file dropped at a point on the page goes to.
    public func importTarget(at point: CGPoint) -> ImportTarget {
        frame(at: point).map { .frame($0.id) } ?? .page
    }

    /// The frontmost frame at a point on the page. Frames are clipped outside the page, so there is none there.
    public func frame(at point: CGPoint) -> Frame? {
        guard CGRect(origin: .zero, size: pageSize).contains(point) else { return nil }
        return frames.last { $0.rect.contains(point) }
    }
}
