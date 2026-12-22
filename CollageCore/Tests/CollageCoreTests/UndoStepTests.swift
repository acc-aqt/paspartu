import CollageCore
import CoreGraphics
import Foundation
import Testing

/// A step that stays open for a while, such as a drag, must never swallow another edit.
@MainActor @Suite(.serialized) struct UndoStepTests {
    let folder: TestFolder
    let editor = Editor()

    init() throws {
        folder = try TestFolder()
    }

    enum OpenStep: CaseIterable {
        case frameDrag, spacing, crop, trim, nudge, background, volume, duration
    }

    private var clip: Frame { editor.project.frames[0] }

    /// A page with a selected clip at the top.
    private func addClip() async throws {
        let file = try await folder.clip("clip.mov", TestClip(sound: TestSound(seconds: 1)))
        #expect(await editor.importMedia(from: [file], onto: .page).isEmpty)
        editor.select([clip.id])
    }

    /// Changes something and leaves the step open, as while the mouse button or key is still down.
    private func begin(_ step: OpenStep) {
        switch step {
        case .frameDrag:
            editor.beginDrag(.move)
            editor.drag(by: CGSize(width: 30, height: 0))
        case .spacing:
            editor.beginDrag(.margin)
            editor.drag(spacingTo: 100)
        case .crop:
            editor.beginCropping(clip.id)
            editor.beginCropGesture(.scroll)
            editor.zoomMedia(by: 2, around: CGPoint(x: 540, y: 360), during: .scroll)
        case .trim:
            editor.beginTrimming(.end, of: clip.id)
            editor.trim(to: 0.7)
        case .nudge:
            editor.nudgeSelection(by: CGSize(width: 1, height: 0))
        case .background:
            editor.changeBackground(to: PageColor(red: 1, green: 0, blue: 0))
        case .volume:
            editor.perform(.setVolume(clip.id, 0.5), in: editor.beginStep())
        case .duration:
            editor.perform(.setDuration(5), in: editor.beginStep())
        }
    }

    @Test(arguments: OpenStep.allCases) func anotherEditIsItsOwnStep(step: OpenStep) async throws {
        try await addClip()
        let start = editor.project
        begin(step)
        let changed = editor.project
        #expect(changed != start)

        editor.perform(.deleteFrames([editor.project.frames[2].id]))

        editor.undo()
        #expect(editor.project == changed)
        editor.undo()
        #expect(editor.project == start)
    }

    @Test(arguments: OpenStep.allCases) func aLateImportIsItsOwnStep(step: OpenStep) async throws {
        try await addClip()
        begin(step)
        let changed = editor.project

        #expect(await editor.importMedia(from: [try folder.photo("late.png")], onto: .page).isEmpty)

        editor.undo()
        #expect(editor.project == changed)
    }

    @Test(arguments: OpenStep.allCases) func aNudgeIsItsOwnStep(step: OpenStep) async throws {
        try await addClip()
        begin(step)
        editor.endCropping()
        let changed = editor.project

        editor.nudgeSelection(by: CGSize(width: 0, height: 1))

        #expect(editor.project != changed)
        editor.undo()
        #expect(editor.project == changed)
    }

    @Test(arguments: OpenStep.allCases) func undoRevertsOnlyTheOpenStep(step: OpenStep) async throws {
        try await addClip()
        editor.perform(.deleteFrames([editor.project.frames[2].id]))
        let start = editor.project
        begin(step)

        editor.undo()

        #expect(editor.project == start)
        #expect(editor.canUndo && editor.canRedo)
    }

    @Test func theRestOfAStepThatHasEndedChangesNothing() async throws {
        try await addClip()
        let step = editor.beginStep()
        editor.perform(.setVolume(clip.id, 0.5), in: step)
        editor.perform(.setMuted(clip.id, true))
        let muted = editor.project

        editor.perform(.setVolume(clip.id, 0.2), in: step)
        editor.endStep(step)

        #expect(editor.project == muted)
    }

    @Test func aHeldKeyDoesNotJoinEditsThatCancelEachOtherOut() {
        let frame = editor.project.frames[0]
        editor.select([frame.id])
        editor.nudgeSelection(by: CGSize(width: 1, height: 0))
        editor.perform(.setSpacing(.gap, to: 30))
        let other = editor.project
        editor.perform([.setSpacing(.gap, to: 16), .setFrameRects([frame.id: frame.rect.offsetBy(dx: 1, dy: 0)])])

        editor.nudgeSelection(by: CGSize(width: 1, height: 0), isRepeat: true)

        editor.undo()
        #expect(editor.project.frames[0].rect.minX == 69)
        editor.undo()
        #expect(editor.project == other)
    }
}
