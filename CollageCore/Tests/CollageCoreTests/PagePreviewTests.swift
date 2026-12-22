import CollageCore
import CoreGraphics
import Foundation
import Testing

@MainActor @Suite struct PagePreviewTests {
    let folder: TestFolder
    let editor: Editor
    let preview: PagePreview

    init() throws {
        folder = try TestFolder()
        editor = Editor()
        preview = PagePreview(mediaStore: editor.mediaStore)
    }

    /// The preview updates in the background, so wait until it shows what the test expects.
    private func pixels(where condition: (Pixels) -> Bool) async throws -> Pixels {
        for _ in 0..<500 {
            if let image = preview.image {
                let pixels = try Pixels(image)
                if condition(pixels) { return pixels }
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        return try Pixels(try #require(preview.image))
    }

    @Test func emptyFramesShowAsGreyDropAreas() async throws {
        preview.show(editor.project, scale: 0.5)

        let page = try await pixels { $0.width == 540 }

        #expect((page.width, page.height) == (540, 960))
        #expect(page[270, 480].isClose(to: RGB(red: 230, green: 230, blue: 230), tolerance: 2))
        #expect(page[15, 480] == .white)
    }

    @Test func showsTheSamePageAsTheExport() async throws {
        let photo = try folder.photo("photo.jpg", width: 1200, height: 900, color: .red) {
            $0.fill(CGRect(x: 0, y: 0, width: 500, height: 450), with: .green)
            $0.fill(CGRect(x: 700, y: 300, width: 200, height: 500), with: .blue)
        }
        let grey = try folder.photo("grey.png", color: .grey)
        _ = await editor.importMedia(from: [photo, grey, photo], onto: .page)
        let cropped = editor.project.frames[2].id
        editor.perform([
            .rotateMedia(in: [cropped], .counterclockwise),
            .zoomMedia(in: cropped, by: 1.7, around: CGPoint(x: 200, y: 1700)),
            .moveMedia(in: cropped, by: CGSize(width: 90, height: -130)),
        ])
        let output = folder.url.appending(path: "out.png")
        try await editor.exportImage(format: .png, scale: .x1, to: output)
        let exported = try Pixels(file: output)

        preview.show(editor.project, scale: 1)
        let shown = try await pixels { page in
            [360, 960, 1560].allSatisfy { page[540, $0].isClose(to: exported[540, $0]) }
        }

        #expect(preview.showsAllMedia)
        for y in stride(from: 1, to: 1919, by: 3) {
            for x in stride(from: 1, to: 1079, by: 3) {
                let nearby = [(0, 0), (-1, 0), (1, 0), (0, -1), (0, 1)].map { exported[x + $0.0, y + $0.1] }
                let matches = nearby.contains { shown[x, y].isClose(to: $0, tolerance: 24) }
                if !matches { Issue.record("(\(x), \(y)) shows \(shown[x, y]) instead of \(exported[x, y])") }
            }
        }
    }

    @Test func theNewestStateWinsAfterManyQuickChanges() async throws {
        _ = await editor.importMedia(from: [try folder.photo("a.png", color: .red)], onto: .page)
        for step in 1...50 { preview.show(editor.project, scale: 0.2 + CGFloat(step) / 100) }
        _ = await editor.importMedia(
            from: [try folder.photo("b.png", color: .blue)], onto: .frame(editor.project.frames[0].id))
        preview.show(editor.project, scale: 0.5)

        let page = try await pixels { $0.width == 540 && $0[270, 180].isClose(to: .blue) }

        #expect(page.width == 540)
        #expect(page[270, 180].isClose(to: .blue))
    }
}
