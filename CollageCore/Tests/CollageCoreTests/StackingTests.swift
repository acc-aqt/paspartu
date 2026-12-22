import CollageCore
import CoreGraphics
import Foundation
import Testing

@MainActor @Suite struct StackingTests {
    let editor = Editor()
    private let ids: [Frame.ID]

    init() {
        editor.select([editor.project.frames[0].id])
        editor.duplicateSelection()
        editor.select([editor.project.frames[1].id])
        editor.duplicateSelection()
        ids = editor.project.frames.map(\.id)
    }

    /// The stacking order from back to front, as positions in the original order.
    private var order: [Int] {
        editor.project.frames.compactMap { ids.firstIndex(of: $0.id) }
    }

    private func select(_ positions: Int...) {
        editor.select(Set(positions.map { ids[$0] }))
    }

    @Test func bringingForwardPassesOneFrame() {
        select(1)

        editor.moveSelection(.forward)

        #expect(order == [0, 2, 1, 3, 4])
        #expect(editor.selection == [ids[1]])
    }

    @Test func severalFramesMoveOneStepAndKeepTheirOrder() {
        select(0, 2)
        editor.moveSelection(.forward)
        #expect(order == [1, 0, 3, 2, 4])

        select(3, 4)
        editor.moveSelection(.forward)
        #expect(order == [1, 0, 2, 3, 4])

        editor.moveSelection(.forward)
        #expect(order == [1, 0, 2, 3, 4])
    }

    @Test func sendingBackwardPassesOneFrame() {
        select(1, 2, 4)

        editor.moveSelection(.backward)
        #expect(order == [1, 2, 0, 4, 3])

        editor.moveSelection(.backward)
        #expect(order == [1, 2, 4, 0, 3])
    }

    @Test func bringingToTheFrontAndSendingToTheBackKeepTheOrder() {
        select(1, 3)

        editor.moveSelection(.toFront)
        #expect(order == [0, 2, 4, 1, 3])

        editor.moveSelection(.toBack)
        #expect(order == [1, 3, 0, 2, 4])
    }

    @Test func eachMoveIsOneUndoStepAndChangesNothingElse() {
        let before = editor.project
        select(0, 2)

        editor.moveSelection(.forward)
        #expect(Set(editor.project.frames.map(\.rect)) == Set(before.frames.map(\.rect)))

        editor.undo()
        #expect(editor.project == before)
        #expect(editor.selection == [ids[0], ids[2]])

        editor.redo()
        #expect(order == [1, 0, 3, 2, 4])
    }

    @Test func aMoveThatChangesNothingIsNoUndoStep() {
        let editor = Editor()

        editor.moveSelection(.forward)
        editor.select([editor.project.frames[2].id])
        editor.moveSelection(.forward)
        editor.moveSelection(.toFront)

        #expect(!editor.canUndo)
    }

    @Test func movingDuringADragKeepsTheDragAsItsOwnStep() {
        let before = editor.project
        select(0)
        editor.beginDrag(.move)
        editor.drag(by: CGSize(width: 50, height: 0))
        let dragged = editor.project

        editor.moveSelection(.forward)

        editor.undo()
        #expect(editor.project == dragged)
        editor.undo()
        #expect(editor.project == before)
    }

    @Test func exportsAndThePointerFollowTheStackingOrder() async throws {
        let folder = try TestFolder()
        let editor = Editor()
        let photos = [try folder.photo("a.png", color: .red), try folder.photo("b.png", color: .blue)]
        _ = await editor.importMedia(from: photos, onto: .page)
        let red = editor.project.frames[0]
        let blue = editor.project.frames[1]
        editor.perform(.setFrameRects([blue.id: red.rect]))
        let center = CGPoint(x: 540, y: 360)
        let output = folder.url.appending(path: "page.png")

        try await editor.exportImage(format: .png, scale: .x1, to: output)
        #expect(try Pixels(file: output)[540, 360].isClose(to: .blue))

        editor.select([red.id])
        editor.moveSelection(.forward)

        try await editor.exportImage(format: .png, scale: .x1, to: output)
        #expect(try Pixels(file: output)[540, 360].isClose(to: .red))
        #expect(editor.frame(at: center)?.id == red.id)
    }
}
