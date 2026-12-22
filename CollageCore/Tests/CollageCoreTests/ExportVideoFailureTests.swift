import AVFoundation
import CollageCore
import Testing

/// Every failure says what went wrong, leaves no new file and keeps an old one.
@MainActor @Suite(.serialized, .timeLimit(.minutes(1))) struct ExportVideoFailureTests {
    let folder: TestFolder
    let target: TestFolder
    let temporary: TestFolder
    let editor = Editor()

    init() throws {
        folder = try TestFolder()
        target = try TestFolder()
        temporary = try TestFolder()
    }

    private func add(_ clip: TestClip = TestClip(secondsPerPicture: 0.5), name: String = "clip.mov") async throws {
        let file = try await folder.clip(name, clip)
        #expect(await editor.importMedia(from: [file], onto: .page).isEmpty)
    }

    private func expectFailure(
        _ expected: ExportError, in target: URL, temporaryRoot: URL? = nil, progress: Progress = Progress(),
        _ sourceLocation: SourceLocation = #_sourceLocation
    ) async {
        await #expect(throws: expected, sourceLocation: sourceLocation) {
            try await editor.exportVideo(
                to: target.appending(path: "out.mp4"), progress: progress,
                temporaryRoot: temporaryRoot ?? temporary.url)
        }
        #expect(temporary.contents.isEmpty, sourceLocation: sourceLocation)
    }

    private func expectFailureKeepingTheOldFile(
        _ expected: ExportError, _ sourceLocation: SourceLocation = #_sourceLocation
    ) async throws {
        let old = try target.file("out.mp4", containing: Data("old".utf8))
        await expectFailure(expected, in: target.url, sourceLocation)
        #expect(target.contents == ["out.mp4"], sourceLocation: sourceLocation)
        #expect(try Data(contentsOf: old) == Data("old".utf8), sourceLocation: sourceLocation)
    }

    @Test func aMissingClipOrPhotoIsNamed() async throws {
        try await add(name: "Beach.mov")
        _ = await editor.importMedia(from: [try folder.photo("Sunset.png")], onto: .page)
        let (clip, photo) = (try #require(editor.project.frames[0].media), try #require(editor.project.frames[1].media))

        let photoFile = editor.mediaStore.url(for: photo)
        let hidden = folder.url.appending(path: "hidden")
        try FileManager.default.moveItem(at: photoFile, to: hidden)
        try await expectFailureKeepingTheOldFile(.unreadableMedia(name: "Sunset"))

        try FileManager.default.moveItem(at: hidden, to: photoFile)
        try FileManager.default.removeItem(at: editor.mediaStore.url(for: clip))
        try await expectFailureKeepingTheOldFile(.unreadableMedia(name: "Beach"))
    }

    @Test func aFolderThatCannotBeWrittenIsNoticedBeforeTheWork() async throws {
        try await add()
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: target.url.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: target.url.path) }
        let progress = Progress()

        await expectFailure(.destinationNotWritable, in: target.url, progress: progress)
        await expectFailure(.destinationNotWritable, in: target.url.appending(path: "missing"), progress: progress)

        #expect(progress.completedUnitCount == 0)
        #expect(target.contents.isEmpty)
    }

    @Test func aLockedFileIsNotReplaced() async throws {
        try await add()
        let old = try target.file("out.mp4", containing: Data("old".utf8))
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: old.path)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: old.path) }

        await expectFailure(.destinationNotWritable, in: target.url)

        #expect(target.contents == ["out.mp4"])
        #expect(try Data(contentsOf: old) == Data("old".utf8))
    }

    @Test func aFullDiskIsReported() async throws {
        try await add(TestClip(secondsPerPicture: 10, sound: TestSound(seconds: 10)))
        let disk = try FullDisk(freeBytes: 100_000)

        await expectFailure(.diskFull, in: disk.url)
        await expectFailure(.diskFull, in: target.url, temporaryRoot: disk.url)

        #expect(try FileManager.default.contentsOfDirectory(atPath: disk.url.path).filter { !$0.hasPrefix(".") } == ["filler"])
        #expect(target.contents.isEmpty)
    }

    /// The preview leaves such a clip out, but an export would have a hole.
    @Test func aClipWithoutAPictureIsNamed() async throws {
        try await add(name: "Good.mov")
        try await add(TestClip(secondsPerPicture: 2), name: "Damaged.mov")
        let file = editor.mediaStore.url(for: try #require(editor.project.frames[1].media))
        var data = try Data(contentsOf: file)
        let start = try #require(data.range(of: Data("mdat".utf8))).upperBound + 8
        let end = try #require(data.range(of: Data("moov".utf8))).lowerBound - 4
        data.resetBytes(in: start..<end)
        try data.write(to: file)

        try await expectFailureKeepingTheOldFile(.unreadableMedia(name: "Damaged"))
    }

    @Test func aClipThatEndsTooEarlyIsReported() async throws {
        // An exported file has its index at the front, so it still opens when its end is missing.
        try await add(TestClip(secondsPerPicture: 5), name: "a.mov")
        let complete = folder.url.appending(path: "complete.mp4")
        try await editor.exportVideo(to: complete, temporaryRoot: temporary.url)
        editor.undo()
        #expect(await editor.importMedia(from: [complete], onto: .page).isEmpty)
        let file = try FileHandle(forWritingTo: editor.mediaStore.url(for: try #require(editor.project.frames[0].media)))
        try file.truncate(atOffset: file.seekToEnd() / 2)
        try file.close()

        try await expectFailureKeepingTheOldFile(.unreadableMedia(name: nil))
    }
}
