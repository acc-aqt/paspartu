import CollageCore
import CoreGraphics
import Testing

@MainActor @Suite struct DuplicateAndDeleteTests {
    let editor = Editor()

    @Test func duplicatingAddsASelectedCopyInFront() async throws {
        let folder = try TestFolder()
        _ = await editor.importMedia(from: [try folder.photo("a.png")], onto: .page)
        let before = editor.project
        let original = before.frames[0]
        editor.select([original.id])

        editor.duplicateSelection()

        #expect(editor.project.frames.count == 4)
        #expect(Array(editor.project.frames.prefix(3)) == before.frames)
        let copy = editor.project.frames[3]
        #expect(copy.id != original.id)
        #expect(copy.media == original.media)
        #expect(copy.crop == original.crop)
        #expect(copy.rect == CGRect(x: 108, y: 108, width: 944, height: 584))
        #expect(editor.selection == [copy.id])

        editor.undo()
        #expect(editor.project == before)
        #expect(editor.selection.isEmpty)
    }

    @Test func deletingRemovesTheSelectedFrameAndUndoBringsItBack() {
        let before = editor.project
        editor.select([before.frames[1].id])

        editor.deleteSelection()

        #expect(editor.project.frames == [before.frames[0], before.frames[2]])
        #expect(editor.selection.isEmpty)

        editor.undo()
        #expect(editor.project == before)
        editor.redo()
        #expect(editor.project.frames.count == 2)
    }

    @Test func withoutASelectionNothingHappens() {
        let before = editor.project

        editor.duplicateSelection()
        editor.deleteSelection()
        editor.beginDrag(.move)
        editor.drag(by: CGSize(width: 10, height: 10))
        editor.endDrag()

        #expect(editor.project == before)
        #expect(!editor.canUndo)
    }

    @Test func aFileForAFrameThatIsGoneFillsAnEmptyFrame() async throws {
        let folder = try TestFolder()
        let deleted = editor.project.frames[0].id
        editor.select([deleted])
        editor.deleteSelection()

        let failures = await editor.importMedia(from: [try folder.photo("a.png")], onto: .frame(deleted))

        #expect(failures.isEmpty)
        #expect(editor.project.frames[0].media != nil)
    }
}
