import CollageCore
import CoreGraphics
import Testing

@MainActor @Suite struct NudgeTests {
    let editor = Editor()

    @Test func nudgingMovesEverySelectedFrameWithoutSnapping() {
        let before = editor.project
        editor.select([before.frames[0].id, before.frames[1].id])

        editor.nudgeSelection(by: CGSize(width: 1, height: -10))

        #expect(editor.project.frames.map(\.rect.origin) == [
            CGPoint(x: 69, y: 58), CGPoint(x: 69, y: 658), CGPoint(x: 68, y: 1268),
        ])
        #expect(editor.snapGuides.isEmpty)
    }

    @Test func everyPressIsOneUndoStepHoweverLongTheKeyIsHeld() {
        let before = editor.project
        editor.select([before.frames[0].id])

        editor.nudgeSelection(by: CGSize(width: 1, height: 0))
        editor.nudgeSelection(by: CGSize(width: 1, height: 0))
        for _ in 1...20 { editor.nudgeSelection(by: CGSize(width: 1, height: 0), isRepeat: true) }
        #expect(editor.project.frames[0].rect.minX == 90)

        editor.undo()
        #expect(editor.project.frames[0].rect.minX == 69)
        editor.undo()
        #expect(editor.project == before)
        editor.redo()
        editor.redo()
        #expect(editor.project.frames[0].rect.minX == 90)
    }

    @Test func aHeldKeyDoesNotJoinAnotherEdit() {
        let frames = editor.project.frames
        editor.select([frames[0].id])
        editor.nudgeSelection(by: CGSize(width: 1, height: 0))
        editor.perform(.deleteFrames([frames[2].id]))

        editor.nudgeSelection(by: CGSize(width: 1, height: 0), isRepeat: true)

        editor.undo()
        #expect(editor.project.frames.count == 2)
        #expect(editor.project.frames[0].rect.minX == 69)
    }

    @Test func undoWhileAKeyIsHeldStartsANewStep() {
        let before = editor.project
        editor.select([before.frames[0].id])
        editor.nudgeSelection(by: CGSize(width: 1, height: 0))
        editor.undo()

        editor.nudgeSelection(by: CGSize(width: 1, height: 0), isRepeat: true)

        #expect(editor.canUndo)
        editor.undo()
        #expect(editor.project == before)
    }

    @Test func nudgingWithoutASelectionIsNoStep() {
        editor.nudgeSelection(by: CGSize(width: 1, height: 0))

        #expect(!editor.canUndo)
    }

    @Test func selectingAFrameWhileAKeyIsHeldStartsANewStep() {
        let before = editor.project
        editor.nudgeSelection(by: CGSize(width: 1, height: 0))
        editor.select([before.frames[0].id])

        editor.nudgeSelection(by: CGSize(width: 1, height: 0), isRepeat: true)

        #expect(editor.canUndo)
        editor.undo()
        #expect(editor.project == before)
    }

    @Test func undoingALaterEditWhileAKeyIsHeldStartsANewStep() {
        let frames = editor.project.frames
        editor.select([frames[0].id])
        editor.nudgeSelection(by: CGSize(width: 1, height: 0))
        editor.perform(.deleteFrames([frames[2].id]))
        editor.undo()

        editor.nudgeSelection(by: CGSize(width: 1, height: 0), isRepeat: true)

        #expect(!editor.canRedo)
        editor.undo()
        #expect(editor.project.frames[0].rect.minX == 69)
    }
}
