import Foundation

/// The folder that holds a project's own copies of its media.
public final class MediaStore: Sendable {
    public let folder: URL

    /// The folder is created when the first file is added.
    public init(folder: URL) {
        self.folder = folder
    }

    /// A store for a project that has not been saved.
    public static func temporary() -> MediaStore {
        MediaStore(folder: FileManager.default.temporaryDirectory
            .appending(path: "UnsavedMedia", directoryHint: .isDirectory)
            .appending(path: UUID().uuidString, directoryHint: .isDirectory))
    }

    public func url(for media: Media) -> URL {
        folder.appending(path: media.file)
    }

    /// Copies a photo or clip into the store, as an APFS clone where possible.
    @concurrent public func addMedia(from original: URL) async throws -> Media {
        let file = UUID().uuidString + "." + original.pathExtension.lowercased()
        let media = ClipFile.isClip(original)
            ? try await ClipFile(url: original).validatedMedia(file: file)
            : Media(file: file, pixelSize: try PhotoFile(url: original).validatedPixelSize())
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: original, to: folder.appending(path: file))
        return media
    }
}
