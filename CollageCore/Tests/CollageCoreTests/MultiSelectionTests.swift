import CollageCore
import CoreGraphics
import Testing

@MainActor @Suite struct MultiSelectionTests {
    let editor = Editor()

    private var ids: [Frame.ID] { editor.project.frames.map(\.id) }

    @Test func clickingSelectsOneFrameAndShiftClickingTogglesIt() {
        #expect(editor.selectionAfterClick(on: ids[0], togglesFrame: false) == [ids[0]])
        #expect(editor.selectionAfterClick(on: ids[0], togglesFrame: true) == [ids[0]])

        editor.select([ids[0], ids[1]])

        #expect(editor.selectionAfterClick(on: ids[0], togglesFrame: false) == [ids[0]])
        #expect(editor.selectionAfterClick(on: ids[2], togglesFrame: false) == [ids[2]])
        #expect(editor.selectionAfterClick(on: ids[0], togglesFrame: true) == [ids[1]])
        #expect(editor.selectionAfterClick(on: ids[2], togglesFrame: true) == Set(ids))
    }

    @Test func aRectangleSelectsTheFramesItTouches() {
        // The frames of the default layout start at y = 68, 668 and 1268.
        let acrossTwo = CGRect(x: 0, y: 600, width: 100, height: 100)

        editor.select(framesIn: acrossTwo, addingTo: [])
        #expect(editor.selection == [ids[0], ids[1]])

        editor.select(framesIn: CGRect(x: 0, y: 1300, width: 100, height: 10), addingTo: [ids[0]])
        #expect(editor.selection == [ids[0], ids[2]])

        editor.select(framesIn: CGRect(x: 0, y: 0, width: 60, height: 1900), addingTo: [])
        #expect(editor.selection.isEmpty)
        #expect(!editor.canUndo)
    }

    @Test func aRectangleDoesNotFindTheHiddenPartOutsideThePage() {
        editor.perform(.setFrameRects([ids[0]: CGRect(x: -200, y: 0, width: 400, height: 100)]))

        editor.select(framesIn: CGRect(x: -150, y: 0, width: 100, height: 100), addingTo: [])
        #expect(editor.selection.isEmpty)

        editor.select(framesIn: CGRect(x: -150, y: 0, width: 200, height: 100), addingTo: [])
        #expect(editor.selection == [ids[0]])
    }

    @Test func selectAllSelectsEveryFrame() {
        editor.selectAll()

        #expect(editor.selection == Set(ids))
        #expect(!editor.canUndo)
    }

    @Test func selectedFramesMoveAndSnapTogetherInOneStep() {
        let before = editor.project
        editor.select([ids[0], ids[1]])

        editor.beginDrag(.move)
        editor.drag(by: CGSize(width: 40, height: 30))
        editor.drag(by: CGSize(width: 4, height: 60), snapDistance: 10)
        editor.endDrag()

        // Horizontally they snap back to the margin.
        #expect(editor.project.frames.map(\.rect.origin) == [
            CGPoint(x: 68, y: 128), CGPoint(x: 68, y: 728), CGPoint(x: 68, y: 1268),
        ])
        editor.undo()
        #expect(editor.project == before)
        #expect(!editor.canUndo)
    }

    @Test func selectedFramesAreDuplicatedAndDeletedTogether() {
        let before = editor.project
        editor.select([ids[0], ids[2]])

        editor.duplicateSelection()
        #expect(editor.project.frames.suffix(2).map(\.rect.origin) == [CGPoint(x: 108, y: 108), CGPoint(x: 108, y: 1308)])
        #expect(editor.selection == Set(ids.suffix(2)))

        editor.deleteSelection()
        #expect(editor.project == before)

        editor.undo()
        editor.undo()
        #expect(editor.project == before)
        #expect(!editor.canUndo)
    }

    @Test func severalFramesCannotBeResized() {
        editor.selectAll()

        editor.beginDrag(.resize(.right))
        editor.drag(by: CGSize(width: -100, height: 0))
        editor.endDrag()

        #expect(!editor.canUndo)
    }
}
