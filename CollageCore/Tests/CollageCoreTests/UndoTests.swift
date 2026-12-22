import CollageCore
import CoreGraphics
import Foundation
import Testing

@MainActor @Suite struct UndoTests {
    let folder: TestFolder
    let editor = Editor()

    init() throws {
        folder = try TestFolder()
    }

    @Test func aNewProjectHasNothingToUndo() {
        let before = editor.project

        editor.undo()
        editor.redo()

        #expect(!editor.canUndo)
        #expect(!editor.canRedo)
        #expect(editor.project == before)
    }

    @Test func replacingMediaCanBeUndoneAndRedone() async throws {
        let frame = editor.project.frames[0].id
        _ = await editor.importMedia(from: [try folder.photo("old.png", color: .red)], onto: .frame(frame))
        let old = editor.project
        _ = await editor.importMedia(from: [try folder.photo("new.png", color: .blue)], onto: .frame(frame))
        let new = editor.project

        editor.undo()
        #expect(editor.project == old)
        let output = folder.url.appending(path: "page.png")
        try await editor.exportImage(format: .png, scale: .x1, to: output)
        #expect(try Pixels(file: output)[540, 360].isClose(to: .red))

        editor.redo()
        #expect(editor.project == new)
        #expect(!editor.canRedo)
    }

    @Test func filesAddedTogetherAreOneStep() async throws {
        let empty = editor.project
        let photo = try folder.photo("a.png")

        _ = await editor.importMedia(from: [photo, photo, photo], onto: .page)
        #expect(editor.project.frames.allSatisfy { $0.media != nil })
        editor.undo()

        #expect(editor.project == empty)
        #expect(!editor.canUndo)
    }

    @Test func aNewEditAfterUndoDropsTheRedoSteps() async throws {
        let photo = try folder.photo("a.png")
        _ = await editor.importMedia(from: [photo], onto: .page)
        editor.undo()

        _ = await editor.importMedia(from: [photo], onto: .frame(editor.project.frames[2].id))

        #expect(!editor.canRedo)
        #expect(editor.canUndo)
    }

    @Test func everythingBetweenBeginAndEndIsOneStep() {
        let before = editor.project
        let frames = before.frames

        let step = editor.beginStep()
        editor.perform(.setFrameRects([frames[0].id: CGRect(x: 0, y: 0, width: 100, height: 100)]), in: step)
        editor.perform(.deleteFrames([frames[1].id]), in: step)
        editor.endStep(step)
        editor.perform(.deleteFrames([frames[2].id]))

        editor.undo()
        #expect(editor.project.frames.map(\.id) == [frames[0].id, frames[2].id])
        editor.undo()
        #expect(editor.project == before)
    }
}
