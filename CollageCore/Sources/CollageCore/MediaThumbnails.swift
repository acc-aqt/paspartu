import CoreGraphics

/// Small pictures of a project's media, for lists. Clips show their first frame, whatever their trim. Each file is
/// decoded once, in the background, and kept for as long as this object exists.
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
        let thumbnail = Task { try? await mediaStore.picture(of: media.untrimmed, longestSide: Self.longestSide) }
        thumbnails[media.file] = thumbnail
        return await thumbnail.value
    }
}
