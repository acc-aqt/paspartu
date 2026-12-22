import CollageCore
import Foundation
import Testing

@MainActor @Suite struct TrimTests {
    let folder: TestFolder
    let editor = Editor()
    private var frame: Frame { editor.project.frames[0] }
    private var clip: Clip? { frame.media?.clip }

    init() throws {
        folder = try TestFolder()
    }

    private func add(seconds: Double, onto target: ImportTarget = .page) async throws {
        let file = try await folder.clip("\(UUID().uuidString).mov", TestClip(secondsPerPicture: seconds))
        #expect(await editor.importMedia(from: [file], onto: target).isEmpty)
    }

    private func trim(_ start: Double, _ end: Double) {
        editor.perform([.trimClip(in: frame.id, .start, to: start), .trimClip(in: frame.id, .end, to: end)])
    }

    @Test func aNewClipPlaysCompletelyAndLoops() async throws {
        try await add(seconds: 2)

        #expect(clip?.trimStart == 0)
        #expect(clip?.trimEnd == 2)
        #expect(clip?.endBehavior == .loop)
    }

    @Test func trimPointsAreOnWholeVideoFrames() async throws {
        try await add(seconds: 2)

        trim(0.51, 1.49)

        #expect(clip?.trimStart == 0.5)
        #expect(clip?.trimEnd == 1.5)
        #expect(editor.project.duration == 1)
    }

    @Test func trimPointsStayInTheClipAndHalfASecondApart() async throws {
        try await add(seconds: 2)

        trim(-3, 100)
        #expect(clip?.trimStart == 0)
        #expect(clip?.trimEnd == 2)

        editor.perform(.trimClip(in: frame.id, .start, to: 5))
        #expect(clip?.trimStart == 1.5)

        editor.perform(.trimClip(in: frame.id, .end, to: 0))
        #expect(clip?.trimEnd == 2)

        trim(0.2, 0)
        #expect(clip?.trimEnd == 0.7)
    }

    /// The clip lasts 0.625 s, which is 18.75 video frames.
    @Test func theEndOfAClipCanAlwaysBeReached() async throws {
        try await add(seconds: 0.625)
        let whole = editor.project
        #expect(clip?.trimEnd == 0.625)

        editor.perform(.trimClip(in: frame.id, .end, to: 0.55))
        #expect(clip?.trimEnd == 17.0 / 30)

        editor.perform(.trimClip(in: frame.id, .end, to: 0.61))
        #expect(editor.project == whole)
    }

    @Test func aClipShorterThanHalfASecondCannotBeTrimmed() async throws {
        try await add(seconds: 0.4)
        let before = editor.project

        trim(0.2, 0.3)

        #expect(clip?.canTrim == false)
        #expect(editor.project == before)
        #expect(frame.media != nil)
    }

    @Test func oneDragIsOneUndoStep() async throws {
        try await add(seconds: 3)
        let before = editor.project

        editor.beginTrimming(.start, of: frame.id)
        for step in 1...20 { editor.trim(to: Double(step) / 10) }
        #expect(editor.activeTrim == ActiveTrim(frame: frame.id, edge: .start))
        #expect(editor.project.duration == 1)
        editor.endTrimming()

        #expect(editor.activeTrim == nil)
        #expect(clip?.trimStart == 2)
        editor.undo()
        #expect(editor.project == before)
        editor.redo()
        #expect(clip?.trimStart == 2)
    }

    @Test func undoDuringADragEndsIt() async throws {
        try await add(seconds: 3)
        let before = editor.project
        editor.beginTrimming(.end, of: frame.id)
        editor.trim(to: 2)

        editor.undo()
        editor.trim(to: 1)

        #expect(editor.project == before)
        #expect(editor.activeTrim == nil)
    }

    @Test func trimmingEndsCropMode() async throws {
        try await add(seconds: 1)
        editor.beginCropping(frame.id)

        editor.beginTrimming(.end, of: frame.id)

        #expect(editor.croppingFrame == nil)
        #expect(editor.selection == [frame.id])
    }

    @Test func aReplacementPlaysCompletelyAndKeepsTheEndBehavior() async throws {
        try await add(seconds: 2)
        trim(0.5, 1.5)
        editor.perform(.setEndBehavior(of: frame.id, .holdLastFrame))

        try await add(seconds: 3, onto: .frame(frame.id))

        #expect(clip?.trimStart == 0)
        #expect(clip?.trimEnd == 3)
        #expect(clip?.endBehavior == .holdLastFrame)
    }

    @Test func aDuplicateKeepsTrimAndEndBehavior() async throws {
        try await add(seconds: 2)
        trim(0.5, 1.5)
        editor.perform(.setEndBehavior(of: frame.id, .holdLastFrame))

        editor.perform(.duplicateFrames([frame.id]))

        let copy = editor.project.frames.last?.media?.clip
        #expect(copy?.trimStart == 0.5)
        #expect(copy?.trimEnd == 1.5)
        #expect(copy?.endBehavior == .holdLastFrame)
    }

    @Test func trimEndBehaviorAndDurationAreSaved() async throws {
        try await add(seconds: 2)
        trim(0.5, 1.5)
        editor.perform([.setEndBehavior(of: frame.id, .holdLastFrame), .setDuration(4)])
        let package = folder.url.appending(path: "a.paspartu")

        try ProjectPackage.save(editor.project, mediaStore: editor.mediaStore, to: package)

        #expect(try ProjectPackage.open(package).project == editor.project)
        #expect(editor.project.durationOverride == 4)
    }

    @Test func clipsSavedBeforeTrimmingExistedPlayCompletely() throws {
        let clip = try JSONDecoder().decode(Clip.self, from: Data(#"{"duration": 2.5, "isMuted": true}"#.utf8))

        #expect(clip.trimStart == 0)
        #expect(clip.trimEnd == 2.5)
        #expect(clip.endBehavior == .loop)
        #expect(clip.isMuted)
    }
}
