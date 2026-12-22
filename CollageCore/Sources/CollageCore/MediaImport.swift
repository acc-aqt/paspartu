import Foundation

public enum ImportTarget: Equatable, Sendable {
    /// Fills or replaces this frame. If it no longer exists, this is the same as `page`.
    case frame(Frame.ID)
    /// Fills the first empty frame.
    case page
}

public enum ImportError: Error, Equatable {
    case unsupportedFormat
    /// A clip that is neither H.264 nor HEVC.
    case unsupportedCodec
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
    /// The first file goes to the target and any others to the next empty frames. Of a Live Photo's two files, only the
    /// still is used. Returns the files that failed.
    public func importMedia(from urls: [URL], onto target: ImportTarget) async -> [ImportFailure] {
        var failures: [ImportFailure] = []
        var target = target
        for url in await LivePhoto.withoutMovies(urls) {
            do {
                try await importMedia(from: url, onto: target)
                target = .page
            } catch {
                failures.append(ImportFailure(fileName: url.lastPathComponent, error: error))
            }
        }
        return failures
    }

    private func importMedia(from url: URL, onto target: ImportTarget) async throws {
        let media = try await mediaStore.addMedia(from: url)
        guard let frame = frameID(for: target) else { throw ImportError.noEmptyFrame }
        perform(.placeMedia(media, in: frame))
    }

    private func frameID(for target: ImportTarget) -> Frame.ID? {
        // The frame can disappear while its media downloads.
        if case .frame(let id) = target, project.frames.contains(where: { $0.id == id }) { return id }
        return project.frames.first { $0.media == nil }?.id
    }
}

extension Project {
    /// What a file dropped at a point on the page goes to.
    public func importTarget(at point: CGPoint) -> ImportTarget {
        frame(at: point).map { .frame($0.id) } ?? .page
    }

    /// The frontmost frame at a point on the page.
    public func frame(at point: CGPoint) -> Frame? {
        frames.last { $0.rect.contains(point) }
    }
}
