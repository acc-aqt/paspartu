import CollageCore
import CoreGraphics
import Foundation
import Testing

@MainActor @Suite struct ResizeTests {
    let editor = Editor()

    /// Drags a handle of the middle frame, which starts at (68, 668) and is 944 x 584.
    private func resize(_ handle: FrameHandle, by translation: CGSize) -> CGRect {
        editor.select([editor.project.frames[1].id])
        editor.beginDrag(.resize(handle))
        editor.drag(by: translation)
        editor.endDrag()
        return editor.project.frames[1].rect
    }

    private func expectClose(_ rect: CGRect, _ expected: CGRect) {
        #expect(abs(rect.minX - expected.minX) < 0.001 && abs(rect.minY - expected.minY) < 0.001
            && abs(rect.width - expected.width) < 0.001 && abs(rect.height - expected.height) < 0.001,
            "\(rect) instead of \(expected)")
    }

    @Test(arguments: [
        (FrameHandle.topLeft, CGSize(width: 472, height: 292), CGRect(x: 540, y: 960, width: 472, height: 292)),
        (.topRight, CGSize(width: -472, height: 292), CGRect(x: 68, y: 960, width: 472, height: 292)),
        (.bottomLeft, CGSize(width: 472, height: -292), CGRect(x: 540, y: 668, width: 472, height: 292)),
        (.bottomRight, CGSize(width: 944, height: 584), CGRect(x: 68, y: 668, width: 1888, height: 1168)),
    ])
    func aCornerScalesTheFrameFromTheOppositeCorner(handle: FrameHandle, translation: CGSize, expected: CGRect) {
        expectClose(resize(handle, by: translation), expected)
    }

    @Test func aCornerKeepsTheShapeWhenThePointerLeavesTheDiagonal() {
        let rect = resize(.bottomRight, by: CGSize(width: 300, height: -40))

        #expect(abs(rect.width / rect.height - 944.0 / 584) < 0.0001)
        #expect(rect.origin == CGPoint(x: 68, y: 668))
        #expect(rect.width > 944)
    }

    @Test(arguments: [
        (FrameHandle.left, CGRect(x: 168, y: 668, width: 844, height: 584)),
        (.right, CGRect(x: 68, y: 668, width: 1044, height: 584)),
        (.top, CGRect(x: 68, y: 718, width: 944, height: 534)),
        (.bottom, CGRect(x: 68, y: 668, width: 944, height: 634)),
    ])
    func anEdgeChangesOneDimension(handle: FrameHandle, expected: CGRect) {
        #expect(resize(handle, by: CGSize(width: 100, height: 50)) == expected)
    }

    @Test(arguments: [
        (FrameHandle.left, CGSize(width: 5000, height: 0), CGRect(x: 952, y: 668, width: 60, height: 584)),
        (.bottom, CGSize(width: 0, height: -5000), CGRect(x: 68, y: 668, width: 944, height: 60)),
        (.bottomRight, CGSize(width: -5000, height: -5000),
         CGRect(x: 68, y: 668, width: 944.0 * 60 / 584, height: 60)),
    ])
    func aFrameNeverBecomesTooSmallToGrab(handle: FrameHandle, translation: CGSize, expected: CGRect) {
        expectClose(resize(handle, by: translation), expected)
    }

    @Test func resizingAffectsOnlyTheSelectedFrameAndIsOneStep() {
        let before = editor.project

        _ = resize(.right, by: CGSize(width: -300, height: 0))

        #expect(editor.project.frames[0] == before.frames[0])
        #expect(editor.project.frames[2] == before.frames[2])
        editor.undo()
        #expect(editor.project == before)
    }

    @Test func anEdgeCropsTheMediaInsteadOfStretchingIt() async throws {
        let folder = try TestFolder()
        let photo = try folder.photo("square.png", width: 300, height: 300) {
            $0.fill(CGRect(x: 100, y: 100, width: 100, height: 100), with: .blue)
        }
        _ = await editor.importMedia(from: [photo], onto: .frame(editor.project.frames[1].id))

        _ = resize(.right, by: CGSize(width: -444, height: 0))

        let output = folder.url.appending(path: "page.png")
        try await editor.exportImage(format: .png, scale: .x1, to: output)
        let page = try Pixels(file: output)
        // The frame is now 500 x 584 around (318, 960). The photo covers it at 584 x 584, its blue square at 195 x 195.
        for (x, y) in [(318 - 94, 960), (318 + 94, 960), (318, 960 - 94), (318, 960 + 94)] {
            #expect(page[x, y].isClose(to: .blue))
        }
        for (x, y) in [(318 - 101, 960), (318 + 101, 960), (318, 960 - 101), (318, 960 + 101)] {
            #expect(page[x, y].isClose(to: .red))
        }
        #expect(page[567, 960].isClose(to: .red))
        #expect(page[569, 960] == .white)
    }
}
