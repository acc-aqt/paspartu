import Foundation

public enum ProjectPackageError: Error, Equatable {
    case unsupportedVersion(Int)
    case damaged
}

/// Reads and writes the document package of a project: `project.json` and a `Media` folder (ADR 0002).
public enum ProjectPackage {
    public struct Opened {
        public let project: Project
        public let mediaStore: MediaStore
        /// How many frames are empty because their media file is no longer in the package.
        public let missingMediaCount: Int
    }

    private struct Header: Decodable {
        let formatVersion: Int
    }

    /// Also removes media the project no longer uses. This is the only safe moment for that: a project that was just
    /// opened has no undo history.
    public static func open(_ package: URL) throws -> Opened {
        var project = try removeUnusedMedia(in: package)
        let mediaStore = MediaStore(package: package)
        let missingMedia = project.removeMedia { !mediaStore.hasFile($0.file) }
        project.removeDurationOverrideWithoutClips()
        return Opened(project: project, mediaStore: mediaStore, missingMediaCount: missingMedia)
    }

    /// Removes nothing if the project is open anywhere else, or if it is incomplete.
    private static func removeUnusedMedia(in package: URL) throws -> Project {
        let folder = mediaFolder(in: package)
        let lock = FolderLock(folder, .exclusive)
        return try withExtendedLifetime(lock) {
            let project = try readProject(in: package)
            let isComplete = project.mediaFiles.allSatisfy {
                FileManager.default.fileExists(atPath: folder.appending(path: $0).path)
            }
            if lock != nil, isComplete { MediaStore.removeUnusedFiles(in: folder, usedBy: project) }
            return project
        }
    }

    /// Creates the package or updates it in place. Media files are only ever added, and `project.json` is replaced last
    /// in one step, so a failed or interrupted save leaves the last version as it was. Replaced media is kept, because
    /// undo may need it. A media file that no longer exists anywhere is left out; `open` reports it.
    public static func save(_ project: Project, mediaStore: MediaStore, to package: URL) throws {
        let folder = mediaFolder(in: package)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for file in mediaStore.savedFiles.union(project.mediaFiles) {
            let target = folder.appending(path: file)
            guard !FileManager.default.fileExists(atPath: target.path) else { continue }
            do {
                try SafeFile.copy(mediaStore.url(forFile: file), to: target)
            } catch CocoaError.fileReadNoSuchFile {
                // Only the original can be missing: a missing target folder is another error.
                continue
            }
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try SafeFile.write(encoder.encode(project), to: projectFile(in: package))
    }

    static func mediaFolder(in package: URL) -> URL {
        package.appending(path: "Media", directoryHint: .isDirectory)
    }

    private static func readProject(in package: URL) throws -> Project {
        let data: Data
        do {
            data = try Data(contentsOf: projectFile(in: package))
        } catch CocoaError.fileReadNoSuchFile {
            throw ProjectPackageError.damaged
        }
        let decoder = JSONDecoder()
        guard let header = try? decoder.decode(Header.self, from: data) else { throw ProjectPackageError.damaged }
        guard header.formatVersion == Project.currentFormatVersion else {
            throw ProjectPackageError.unsupportedVersion(header.formatVersion)
        }
        guard let project = try? decoder.decode(Project.self, from: data),
              project.mediaFiles.allSatisfy(isPlainFileName)
        else { throw ProjectPackageError.damaged }
        return project
    }

    /// Anything else could make the app read or write outside the package.
    private static func isPlainFileName(_ name: String) -> Bool {
        !name.isEmpty && !name.hasPrefix(".") && !name.contains("/")
    }

    private static func projectFile(in package: URL) -> URL {
        package.appending(path: "project.json")
    }
}

extension Project {
    var mediaFiles: Set<String> {
        Set(frames.compactMap(\.media?.file))
    }
}

private extension Project {
    /// Empties the frames whose media matches and returns how many there were.
    mutating func removeMedia(where matches: (Media) -> Bool) -> Int {
        let indices = frames.indices.filter { frames[$0].media.map(matches) ?? false }
        for index in indices {
            frames[index].media = nil
            frames[index].crop = Crop()
        }
        return indices.count
    }
}
