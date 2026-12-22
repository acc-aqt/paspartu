import CoreGraphics

/// Small pictures of a project's media, for lists. Each file is decoded once, in the background, and kept for as long
/// as this object exists.
@MainActor public final class MediaThumbnails {
    private static let longestSide: CGFloat = 160

    private let mediaStore: MediaStore
    private var thumbnails: [String: Task<CGImage?, Never>] = [:]

    public init(mediaStore: MediaStore) {
        self.mediaStore = mediaStore
    }

    /// Nil if the file can't be read.
    public func thumbnail(of media: Media) async -> CGImage? {
        if let thumbnail = thumbnails[media.file] { return await thumbnail.value }
        let url = mediaStore.url(for: media)
        let thumbnail = Task { try? await PhotoFile(url: url).decode(longestSide: Self.longestSide) }
        thumbnails[media.file] = thumbnail
        return await thumbnail.value
    }
}
