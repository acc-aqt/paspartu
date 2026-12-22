import CollageCore
import CoreGraphics
import Foundation
import Testing

@MainActor @Suite struct RotateTests {
    let folder: TestFolder
    let editor = Editor()

    init() throws {
        folder = try TestFolder()
    }

    private var frame: Frame { editor.project.frames[0] }

    /// Red at the top left, green at the top right, blue at the bottom left and grey at the bottom right.
    private func placeFourColors() async throws {
        let photo = try folder.photo("colors.png", width: 400, height: 400, color: .grey) {
            $0.fill(CGRect(x: 0, y: 0, width: 200, height: 200), with: .red)
            $0.fill(CGRect(x: 200, y: 0, width: 200, height: 200), with: .green)
            $0.fill(CGRect(x: 0, y: 200, width: 200, height: 200), with: .blue)
        }
        _ = await editor.importMedia(from: [photo], onto: .frame(frame.id))
        editor.select([frame.id])
    }

    @Test(arguments: [
        (1, [RGB.blue, .red, .grey, .green]), (2, [.grey, .blue, .green, .red]), (3, [.green, .grey, .red, .blue]),
        (4, [.red, .green, .blue, .grey]),
    ])
    func rotatingTurnsTheExportedMediaClockwise(times: Int, expected: [RGB]) async throws {
        try await placeFourColors()
        let rect = frame.rect

        for _ in 0..<times { editor.rotateSelection(.clockwise) }

        #expect(frame.rect == rect)
        let output = folder.url.appending(path: "page.png")
        try await editor.exportImage(format: .png, scale: .x1, to: output)
        let page = try Pixels(file: output)
        let corners = [(70, 70), (1009, 70), (70, 649), (1009, 649)]
        for ((x, y), color) in zip(corners, expected) {
            #expect(page[x, y].isClose(to: color), "(\(x), \(y)) is \(page[x, y])")
        }
        #expect(page[66, 360] == .white)
        #expect(page[540, 654] == .white)
    }

    @Test func rotatingBackRestoresTheCropExactly() async throws {
        try await placeFourColors()
        let before = editor.project

        editor.rotateSelection(.clockwise)
        #expect(editor.project != before)
        editor.rotateSelection(.counterclockwise)

        #expect(editor.project == before)
    }

    @Test func eachRotationIsOneUndoStep() async throws {
        try await placeFourColors()
        editor.rotateSelection(.clockwise)
        editor.rotateSelection(.clockwise)

        editor.undo()

        #expect(frame.crop.rotation == .clockwise)
    }

    @Test func anEmptyFrameHasNothingToRotate() {
        let before = editor.project
        editor.select([frame.id])

        editor.rotateSelection(.clockwise)

        #expect(!editor.canRotateSelection)
        #expect(editor.project == before)
        #expect(!editor.canUndo)
    }
}
