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

    /// Copies a photo into the store, as an APFS clone where possible.
    @concurrent public func addPhoto(from original: URL) async throws -> Media {
        let pixelSize = try PhotoFile(url: original).validatedPixelSize()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = UUID().uuidString + "." + original.pathExtension.lowercased()
        try FileManager.default.copyItem(at: original, to: folder.appending(path: file))
        return Media(file: file, pixelSize: pixelSize, name: original.deletingPathExtension().lastPathComponent)
    }
}
