import CollageCore
import CoreGraphics
import Testing

@MainActor @Suite struct SelectAndMoveTests {
    let editor = Editor()

    @Test func pointingAtTheSelectedFrameOutsideThePageStillFindsIt() {
        let frame = editor.project.frames[0].id
        editor.select([frame])
        editor.beginDrag(.move)
        editor.drag(by: CGSize(width: -200, height: 0))
        editor.endDrag()
        let outside = CGPoint(x: -100, y: 300)

        #expect(editor.frame(at: outside)?.id == frame)
        #expect(editor.project.importTarget(at: outside) == .page)

        editor.select([])
        #expect(editor.frame(at: outside) == nil)
    }

    @Test func pointingAtOverlappingFramesFindsTheFrontOne() {
        let frames = editor.project.frames
        editor.select([frames[1].id])
        editor.beginDrag(.move)
        editor.drag(by: CGSize(width: 0, height: -300))
        editor.endDrag()
        editor.select([frames[0].id])

        #expect(editor.frame(at: CGPoint(x: 540, y: 500))?.id == frames[1].id)
        #expect(editor.frame(at: CGPoint(x: 540, y: 200))?.id == frames[0].id)
        #expect(editor.frame(at: CGPoint(x: 540, y: 1100)) == nil)
    }

    @Test func selectingIsNotAnUndoStep() {
        let frame = editor.project.frames[1].id

        editor.select([frame])

        #expect(editor.selection == [frame])
        #expect(!editor.canUndo)
    }

    @Test func movingASelectedFrameChangesOnlyItsPosition() {
        let before = editor.project
        editor.select([before.frames[1].id])

        editor.beginDrag(.move)
        editor.drag(by: CGSize(width: 10, height: 10))
        editor.drag(by: CGSize(width: 100.4, height: -49.7))
        editor.endDrag()

        #expect(editor.project.frames[1].rect == CGRect(x: 168, y: 618, width: 944, height: 584))
        #expect(editor.project.frames[0] == before.frames[0])
        #expect(editor.project.frames[2] == before.frames[2])
    }

    @Test func oneDragIsOneUndoStep() {
        let before = editor.project
        editor.select([before.frames[0].id])
        editor.beginDrag(.move)
        for step in 1...20 { editor.drag(by: CGSize(width: step, height: step)) }
        editor.endDrag()
        let after = editor.project

        editor.undo()
        #expect(editor.project == before)
        #expect(!editor.canUndo)

        editor.redo()
        #expect(editor.project == after)
    }

    @Test func aDragThatEndsWhereItStartedIsNoStep() {
        editor.select([editor.project.frames[0].id])

        editor.beginDrag(.move)
        editor.drag(by: CGSize(width: 50, height: 0))
        editor.drag(by: .zero)
        editor.endDrag()

        #expect(!editor.canUndo)
    }

    @Test func undoDuringADragRevertsItAndEndsIt() {
        let before = editor.project
        editor.select([before.frames[0].id])
        editor.beginDrag(.move)
        editor.drag(by: CGSize(width: 50, height: 0))

        editor.undo()
        editor.drag(by: CGSize(width: 60, height: 0))
        editor.endDrag()

        #expect(editor.project == before)
        #expect(editor.canRedo)
    }
}
