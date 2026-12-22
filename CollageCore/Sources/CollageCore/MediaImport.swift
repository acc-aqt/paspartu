import Foundation

public enum ImportTarget: Equatable, Sendable {
    /// Fills or replaces this frame.
    case frame(Frame.ID)
    /// Fills the first empty frame.
    case page
}

public enum ImportError: Error, Equatable {
    case unsupportedFormat
    case unreadableFile
    case noEmptyFrame
}

public struct ImportFailure: Sendable {
    public let fileName: String
    public let error: any Error
}

extension Editor {
    /// The first file goes to the target and any others to the next empty frames. Returns the files that failed.
    public func importMedia(from urls: [URL], onto target: ImportTarget) async -> [ImportFailure] {
        var failures: [ImportFailure] = []
        var target = target
        for url in urls {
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
        let media = try await mediaStore.addPhoto(from: url)
        guard let frame = frameID(for: target) else { throw ImportError.noEmptyFrame }
        perform(.placeMedia(media, in: frame))
    }

    private func frameID(for target: ImportTarget) -> Frame.ID? {
        switch target {
        case .frame(let id): id
        case .page: project.frames.first { $0.media == nil }?.id
        }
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
