import CollageCore
import Testing

/// What the export window says before the export starts.
@MainActor @Suite struct ExportWarningTests {
    let folder: TestFolder
    let editor = Editor()

    init() throws {
        folder = try TestFolder()
    }

    private func addPhotos(_ count: Int) async throws {
        let photo = try folder.photo("a.png")
        #expect(await editor.importMedia(from: Array(repeating: photo, count: count), onto: .page).isEmpty)
    }

    @Test(arguments: [ExportKind.image, .video])
    func emptyFramesAreCounted(kind: ExportKind) async throws {
        try await addPhotos(1)

        #expect(editor.project.exportWarnings(for: kind) == [.emptyFrames(count: 2)])
    }

    @Test func aFullPageHasNoWarnings() async throws {
        try await addPhotos(3)

        #expect(editor.project.exportWarnings(for: .image).isEmpty)
    }

    @Test func aVideoLongerThanAMinuteMayBeSplit() async throws {
        let clip = try await folder.clip("a.mov", TestClip(secondsPerPicture: 1))
        #expect(await editor.importMedia(from: [clip, clip, clip], onto: .page).isEmpty)

        editor.perform(.setDuration(60))
        #expect(editor.project.exportWarnings(for: .video).isEmpty)
        editor.perform(.setDuration(61))
        #expect(editor.project.exportWarnings(for: .video) == [.longerThanOneStory])
        #expect(editor.project.exportWarnings(for: .image).isEmpty)
    }

    @Test func aPageNeedsMediaToBeExported() async throws {
        #expect(!editor.project.hasMedia)
        try await addPhotos(1)
        #expect(editor.project.hasMedia)
        editor.undo()
        #expect(!editor.project.hasMedia)
    }
}
