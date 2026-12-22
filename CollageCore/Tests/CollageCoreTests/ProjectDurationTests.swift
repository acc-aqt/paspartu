import CollageCore
import Foundation
import Testing

@MainActor @Suite struct ProjectDurationTests {
    let folder: TestFolder
    let editor = Editor()

    init() throws {
        folder = try TestFolder()
    }

    private func add(seconds: Double) async throws {
        let file = try await folder.clip("\(UUID().uuidString).mov", TestClip(secondsPerPicture: seconds))
        #expect(await editor.importMedia(from: [file], onto: .page).isEmpty)
    }

    @Test func theLongestTrimmedClipDecides() async throws {
        try await add(seconds: 3)
        try await add(seconds: 2)
        #expect(editor.project.duration == 3)

        editor.perform(.trimClip(in: editor.project.frames[0].id, .end, to: 1))

        #expect(editor.project.duration == 2)
        editor.undo()
        #expect(editor.project.duration == 3)
    }

    @Test func theUserCanOverrideTheDurationAndGoBack() async throws {
        try await add(seconds: 2)

        editor.perform(.setDuration(5))
        #expect(editor.project.duration == 5)
        #expect(editor.project.automaticDuration == 2)

        editor.perform(.setDuration(1.51))
        #expect(editor.project.duration == 1.5)

        editor.perform(.setDuration(nil))
        #expect(editor.project.duration == 2)
        editor.undo()
        #expect(editor.project.duration == 1.5)
    }

    @Test func theOverrideIsFromOneSecondToTenMinutes() async throws {
        try await add(seconds: 2)

        editor.perform(.setDuration(0))
        #expect(editor.project.duration == 1)
        editor.perform(.setDuration(10_000))
        #expect(editor.project.duration == 600)
    }

    @Test func aPageWithoutClipsHasNoDuration() {
        editor.perform(.setDuration(5))

        #expect(editor.project.duration == 0)
    }

    @Test func theOverrideGoesWithTheLastClip() async throws {
        try await add(seconds: 1)
        try await add(seconds: 2)
        editor.perform(.setDuration(5))

        editor.perform(.deleteFrames([editor.project.frames[0].id]))
        #expect(editor.project.durationOverride == 5)
        let photo = try folder.photo("a.png")
        _ = await editor.importMedia(from: [photo], onto: .frame(editor.project.frames[0].id))
        #expect(editor.project.durationOverride == nil)

        editor.undo()
        #expect(editor.project.duration == 5)
        editor.redo()
        try await add(seconds: 2)
        #expect(editor.project.duration == 2)
    }

    @Test func theOverrideGoesWithTheLastClipThatIsMissingWhenOpening() async throws {
        try await add(seconds: 1)
        editor.perform(.setDuration(5))
        let package = folder.url.appending(path: "a.paspartu")
        try ProjectPackage.save(editor.project, mediaStore: editor.mediaStore, to: package)
        try FileManager.default.removeItem(at: package.appending(path: "Media"))

        #expect(try ProjectPackage.open(package).project.durationOverride == nil)
    }

    @Test func instagramMaySplitStoriesLongerThanAMinute() async throws {
        try await add(seconds: 1)

        editor.perform(.setDuration(60))
        #expect(!editor.project.isLongerThanOneStory)
        editor.perform(.setDuration(60 + 1.0 / 30))
        #expect(editor.project.isLongerThanOneStory)
    }
}
