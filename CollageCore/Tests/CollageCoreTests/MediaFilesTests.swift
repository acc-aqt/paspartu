import CollageCore
import CoreGraphics
import Foundation
import Testing

/// Where media files live, and when they may be removed.
@MainActor @Suite struct MediaFilesTests {
    let folder: TestFolder
    let editor: Editor
    let package: URL

    init() throws {
        folder = try TestFolder()
        editor = Editor()
        package = folder.url.appending(path: "Story.paspartu")
    }

    private func placePhoto(_ name: String) async throws -> Media {
        let frame = editor.project.frames[0].id
        #expect(await editor.importMedia(from: [try folder.photo(name)], onto: .frame(frame)).isEmpty)
        return try #require(editor.project.frames[0].media)
    }

    private func save(to url: URL) throws {
        try ProjectPackage.save(editor.project, mediaStore: editor.mediaStore, to: url)
        editor.mediaStore.use(package: url)
    }

    private func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    /// Saves a photo and then its replacement, so that the package holds one file the project no longer uses.
    private func saveReplacedPhoto() async throws -> (old: URL, new: URL) {
        let old = try await placePhoto("old.png")
        try save(to: package)
        let new = try await placePhoto("new.png")
        try save(to: package)
        return (editor.mediaStore.url(for: old), editor.mediaStore.url(for: new))
    }

    @Test func savingKeepsReplacedMediaForUndo() async throws {
        let saved = try await saveReplacedPhoto()

        #expect(saved.old.path.hasPrefix(package.path))
        #expect(exists(saved.old))
        #expect(exists(saved.new))
    }

    @Test func savingInAnotherPlaceKeepsReplacedMediaForUndo() async throws {
        let old = try await placePhoto("old.png")
        try save(to: package)
        _ = try await placePhoto("new.png")

        try save(to: folder.url.appending(path: "Copy.paspartu"))
        try FileManager.default.removeItem(at: package)

        #expect(exists(editor.mediaStore.url(for: old)))
    }

    @Test func openingRemovesOnlyUnusedMedia() async throws {
        let opened = try await { () async throws -> (old: URL, new: URL) in
            let other = Editor()
            let frame = other.project.frames[0].id
            _ = await other.importMedia(from: [try folder.photo("old.png")], onto: .frame(frame))
            let old = try #require(other.project.frames[0].media).file
            try ProjectPackage.save(other.project, mediaStore: other.mediaStore, to: package)
            _ = await other.importMedia(from: [try folder.photo("new.png")], onto: .frame(frame))
            let new = try #require(other.project.frames[0].media).file
            try ProjectPackage.save(other.project, mediaStore: other.mediaStore, to: package)
            let media = package.appending(path: "Media")
            return (media.appending(path: old), media.appending(path: new))
        }()
        let foreign = package.appending(path: "Media/notes.txt")
        try Data("mine".utf8).write(to: foreign)

        _ = try ProjectPackage.open(package)

        #expect(!exists(opened.old))
        #expect(exists(opened.new))
        #expect(exists(foreign))
        #expect(exists(folder.url.appending(path: "old.png")))
    }

    @Test func openingAProjectThatIsStillOpenElsewhereRemovesNothing() async throws {
        let saved = try await saveReplacedPhoto()

        _ = try ProjectPackage.open(package)

        #expect(exists(saved.old))
        #expect(exists(saved.new))
    }

    @Test func aReopenedProjectIsProtectedFromCleanupToo() async throws {
        _ = try await placePhoto("old.png")
        try save(to: package)
        let copy = folder.url.appending(path: "Copy.paspartu")
        try ProjectPackage.save(editor.project, mediaStore: editor.mediaStore, to: copy)

        let opened = try ProjectPackage.open(copy)
        let old = opened.mediaStore.url(for: try #require(opened.project.frames[0].media))
        try ProjectPackage.save(Project(), mediaStore: opened.mediaStore, to: copy)
        _ = try ProjectPackage.open(copy)

        #expect(exists(old))
    }

    @Test func openingNeverRemovesFilesThroughALinkedMediaFolder() async throws {
        try ProjectPackage.save(editor.project, mediaStore: editor.mediaStore, to: package)
        let outside = folder.url.appending(path: "Outside")
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        let precious = outside.appending(path: UUID().uuidString + ".png")
        try Data("precious".utf8).write(to: precious)
        try FileManager.default.removeItem(at: package.appending(path: "Media"))
        try FileManager.default.createSymbolicLink(at: package.appending(path: "Media"), withDestinationURL: outside)

        _ = try ProjectPackage.open(package)

        #expect(exists(precious))
    }

    @Test func mediaIsClonedOnTheSameVolume() async throws {
        let values = try folder.url.resourceValues(forKeys: [.volumeSupportsFileCloningKey])
        try #require(values.volumeSupportsFileCloning == true)
        let original = folder.url.appending(path: "a.png")
        let media = try await placePhoto("a.png")

        try save(to: package)

        for file in [original, editor.mediaStore.url(for: media)] {
            #expect(try file.resourceValues(forKeys: [.mayShareFileContentKey]).mayShareFileContent == true)
        }
        let identifiers = try [original, editor.mediaStore.url(for: media)].map {
            try $0.resourceValues(forKeys: [.fileContentIdentifierKey]).fileContentIdentifier
        }
        #expect(identifiers[0] != nil)
        #expect(identifiers[0] == identifiers[1])
    }

    @Test func aLinkIsImportedAsTheFileItPointsTo() async throws {
        let original = try folder.photo("a.png")
        let link = folder.url.appending(path: "link.png")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: original)
        _ = await editor.importMedia(from: [link], onto: .page)
        try save(to: package)

        try FileManager.default.removeItem(at: original)

        #expect(try ProjectPackage.open(package).missingMediaCount == 0)
    }

    @Test func aLockedOriginalGivesAnUnlockedCopy() async throws {
        let original = try folder.photo("a.png")
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: original.path)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: original.path) }

        #expect(await editor.importMedia(from: [original], onto: .page).isEmpty)
        try save(to: package)

        #expect(throws: Never.self) { try FileManager.default.removeItem(at: package) }
    }

    @Test func temporaryMediaIsRemovedWithItsProject() async throws {
        let root = folder.url.appending(path: "Temporary")
        var store: MediaStore? = MediaStore(temporaryRoot: root)
        let media = try await store!.addMedia(from: try folder.photo("a.png"))
        let file = store!.url(for: media)
        #expect(file.path.hasPrefix(root.path) && exists(file))

        store = nil

        #expect(!exists(file))
    }

    @Test func leftoversOfACrashAreRemovedButNothingElse() async throws {
        let root = folder.url.appending(path: "Temporary")
        let store = MediaStore(temporaryRoot: root)
        let media = try await store.addMedia(from: try folder.photo("a.png"))
        let leftover = root.appending(path: UUID().uuidString)
        let foreign = root.appending(path: "Something else")
        for folder in [leftover, foreign] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data("x".utf8).write(to: folder.appending(path: "file"))
        }

        MediaStore.removeLeftovers(in: root)

        #expect(!exists(leftover))
        #expect(exists(foreign))
        #expect(exists(store.url(for: media)))
    }

    @Test func receivedFilesLeftBehindByACrashAreRemovedButNotThoseInUse() async throws {
        let root = folder.url.appending(path: "Temporary")
        func receiveFile() throws -> MediaTransfer {
            let transfer = MediaTransfer(temporaryRoot: root)
            try Data("x".utf8).write(to: transfer.folder.appending(path: "file"))
            return transfer
        }
        let inUse = try receiveFile()
        // The system drops the lock of a crashed app, as it does here when the transfer is gone.
        let leftover = try receiveFile().folder
        #expect(exists(leftover))

        MediaStore.removeLeftovers(in: root)

        #expect(!exists(leftover))
        #expect(exists(inUse.folder.appending(path: "file")))
    }
}
