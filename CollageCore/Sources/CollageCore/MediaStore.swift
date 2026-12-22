import Foundation
import Synchronization

/// Finds and collects the media files of one open project. New files wait in a temporary folder until the project is
/// saved; saved files are in the project's package. Both stay available as long as the store exists, because undo and
/// running previews or exports may still need them.
public final class MediaStore: Sendable {
    public static let defaultTemporaryRoot = FileManager.default.temporaryDirectory
        .appending(path: "UnsavedMedia", directoryHint: .isDirectory)

    private struct SavedMedia {
        let folder: URL
        /// Tells other running copies of the app not to clean up this folder.
        let lock: FolderLock?

        init(package: URL) {
            folder = ProjectPackage.mediaFolder(in: package)
            lock = FolderLock(folder, .shared)
        }
    }

    private let temporaryFolder: URL
    private let temporaryLock = Mutex<FolderLock?>(nil)
    private let savedMedia: Mutex<SavedMedia?>

    /// `package` is the project's package, or nil for a project that has never been saved.
    public init(package: URL? = nil, temporaryRoot: URL = MediaStore.defaultTemporaryRoot) {
        temporaryFolder = temporaryRoot.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        savedMedia = Mutex(package.map(SavedMedia.init))
    }

    deinit {
        if temporaryLock.withLock({ $0 != nil }) {
            try? FileManager.default.removeItem(at: temporaryFolder)
        }
    }

    /// Call this when the project gets a package or its package moves.
    public func use(package: URL) {
        let saved = SavedMedia(package: package)
        savedMedia.withLock { $0 = saved }
    }

    public func url(for media: Media) -> URL {
        url(forFile: media.file)
    }

    /// Copies a photo or clip into the store, as an APFS clone where possible.
    @concurrent public func addMedia(from original: URL) async throws -> Media {
        let (pixelSize, clip) = try await validate(original)
        try createTemporaryFolder()
        let file = UUID().uuidString + "." + original.pathExtension.lowercased()
        try SafeFile.copy(original, to: temporaryFolder.appending(path: file))
        return Media(
            file: file, pixelSize: pixelSize, clip: clip, name: original.deletingPathExtension().lastPathComponent)
    }

    private func validate(_ original: URL) async throws -> (CGSize, Clip?) {
        guard ClipFile.isClip(original) else { return (try PhotoFile(url: original).validatedPixelSize(), nil) }
        return try await ClipFile(url: original).validatedSizeAndClip()
    }

    func url(forFile file: String) -> URL {
        if let saved = savedMedia.withLock({ $0?.folder })?.appending(path: file),
           FileManager.default.fileExists(atPath: saved.path) {
            return saved
        }
        return temporaryFolder.appending(path: file)
    }

    func hasFile(_ file: String) -> Bool {
        FileManager.default.fileExists(atPath: url(forFile: file).path)
    }

    /// The media files in the project's package, including those only undo still needs.
    var savedFiles: Set<String> {
        guard let folder = savedMedia.withLock({ $0?.folder }) else { return [] }
        return Set(Self.ownFiles(in: folder).filter { !$0.hasPrefix(".") })
    }

    /// The folder is locked right after it is created. If another copy of the app cleans it up in between, try again.
    private func createTemporaryFolder() throws {
        try temporaryLock.withLock { lock in
            for _ in 0..<5 where lock == nil {
                try FileManager.default.createDirectory(at: temporaryFolder, withIntermediateDirectories: true)
                let newLock = FolderLock(temporaryFolder, .shared)
                if FileManager.default.fileExists(atPath: temporaryFolder.path) { lock = newLock }
            }
            if lock == nil { throw CocoaError(.fileWriteUnknown) }
        }
    }
}

// MARK: - Cleaning up

extension MediaStore {
    /// Removes temporary media that a crashed or closed app left behind. Folders in use are kept.
    public static func removeLeftovers(in temporaryRoot: URL = defaultTemporaryRoot) {
        for name in contents(of: temporaryRoot) where UUID(uuidString: name) != nil {
            let folder = temporaryRoot.appending(path: name, directoryHint: .isDirectory)
            guard let lock = FolderLock(folder, .exclusive) else { continue }
            withExtendedLifetime(lock) { try? FileManager.default.removeItem(at: folder) }
        }
    }

    static func removeUnusedFiles(in folder: URL, usedBy project: Project) {
        for file in ownFiles(in: folder) where !project.mediaFiles.contains(file) {
            try? FileManager.default.removeItem(at: folder.appending(path: file))
        }
    }

    /// Files this app named, including unfinished copies. Anything else in the folder is not ours to touch.
    private static func ownFiles(in folder: URL) -> [String] {
        contents(of: folder).filter { name in
            let stem = name.trimmingPrefix(".").prefix { $0 != "." }
            return UUID(uuidString: String(stem)) != nil
        }
    }

    private static func contents(of folder: URL) -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
    }
}
