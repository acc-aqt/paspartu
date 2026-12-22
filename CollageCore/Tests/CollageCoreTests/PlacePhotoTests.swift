import CollageCore
import CoreGraphics
import Foundation
import Testing

@MainActor @Suite struct PlacePhotoTests {
    let folder: TestFolder
    let editor: Editor

    init() throws {
        folder = try TestFolder()
        editor = Editor()
    }

    private func exportedPage() async throws -> Pixels {
        let output = folder.url.appending(path: "page.png")
        try await editor.exportImage(format: .png, scale: .x1, to: output)
        return try Pixels(file: output)
    }

    @Test func aPhotoFillsItsFrameCenteredAndWithoutStretching() async throws {
        let photo = try folder.photo("square.png", width: 300, height: 300) {
            $0.fill(CGRect(x: 100, y: 100, width: 100, height: 100), with: .blue)
        }
        let frame = editor.project.frames[0]

        _ = await editor.importMedia(from: [photo], onto: .frame(frame.id))

        #expect(editor.project.frames[0].rect == frame.rect)
        let page = try await exportedPage()
        for (x, y) in [(70, 70), (1009, 70), (70, 649), (1009, 649)] {
            #expect(page[x, y].isClose(to: .red))
        }
        // 944 / 300 scales the 100 px square to 315 px, around the frame's center at (540, 360).
        for (x, y) in [(540 - 154, 360), (540 + 154, 360), (540, 360 - 154), (540, 360 + 154)] {
            #expect(page[x, y].isClose(to: .blue))
        }
        for (x, y) in [(540 - 162, 360), (540 + 162, 360), (540, 360 - 162), (540, 360 + 162)] {
            #expect(page[x, y].isClose(to: .red))
        }
    }

    @Test func aPhotoDroppedOnAFilledFrameReplacesItsMediaOnly() async throws {
        let frame = editor.project.frames[1]
        _ = await editor.importMedia(from: [try folder.photo("old.png", color: .red)], onto: .frame(frame.id))
        let before = editor.project

        _ = await editor.importMedia(
            from: [try folder.photo("new.png", width: 100, height: 400, color: .blue)], onto: .frame(frame.id))

        #expect(editor.project.frames.map(\.id) == before.frames.map(\.id))
        #expect(editor.project.frames.map(\.rect) == before.frames.map(\.rect))
        #expect(editor.project.frames[1].media?.pixelSize == CGSize(width: 100, height: 400))
        #expect(try await exportedPage()[540, 960].isClose(to: .blue))
    }

    @Test func photosDroppedElsewhereFillTheFirstEmptyFrames() async throws {
        let middle = editor.project.frames[1].id
        _ = await editor.importMedia(from: [try folder.photo("a.png", color: .red)], onto: .frame(middle))

        _ = await editor.importMedia(from: [try folder.photo("b.png", color: .green)], onto: .page)
        _ = await editor.importMedia(from: [try folder.photo("c.png", color: .blue)], onto: .page)

        let page = try await exportedPage()
        #expect(page[540, 360].isClose(to: .green))
        #expect(page[540, 960].isClose(to: .red))
        #expect(page[540, 1560].isClose(to: .blue))
    }

    @Test func aPointOnThePageFindsTheFrameUnderIt() {
        let frames = editor.project.frames

        #expect(editor.project.importTarget(at: CGPoint(x: 540, y: 960)) == .frame(frames[1].id))
        #expect(editor.project.importTarget(at: CGPoint(x: 540, y: 660)) == .page)
        #expect(editor.project.importTarget(at: CGPoint(x: -20, y: 960)) == .page)
    }

    @Test(arguments: ["photo.jpg", "photo.png", "photo.heic"])
    func photosAppearUpright(name: String) async throws {
        // Stored on its side: the left half of the file is the top of the photo once it is turned.
        let photo = try folder.photo(name, width: 400, height: 300, color: .red, orientation: .right) {
            $0.fill(CGRect(x: 200, y: 0, width: 200, height: 300), with: .blue)
        }

        let failures = await editor.importMedia(from: [photo], onto: .page)

        #expect(failures.isEmpty)
        #expect(editor.project.frames[0].media?.pixelSize == CGSize(width: 300, height: 400))
        let page = try await exportedPage()
        #expect(page[100, 300].isClose(to: .red))
        #expect(page[980, 300].isClose(to: .red))
        #expect(page[100, 420].isClose(to: .blue))
        #expect(page[980, 420].isClose(to: .blue))
    }

    @Test func webPPhotosWork() async throws {
        // 16x8 pixels, red on the left and blue on the right.
        let webP = try #require(Data(base64Encoded: "UklGRigAAABXRUJQVlA4TBwAAAAvD8ABAA8wHvdQvRXy/EcLxILJ/KU7U4jof+QA"))

        let failures = await editor.importMedia(from: [try folder.file("photo.webp", containing: webP)], onto: .page)

        #expect(failures.isEmpty)
        let page = try await exportedPage()
        #expect(page[200, 360].isClose(to: .red))
        #expect(page[880, 360].isClose(to: .blue))
    }

    @Test func filesThatCannotBeImportedAreReportedAndChangeNothing() async throws {
        let before = editor.project
        let text = try folder.file("notes.txt", containing: Data("hello".utf8))
        let gif = try folder.photo("animation.gif")
        let damaged = try folder.file("damaged.jpg", containing: Data("not a photo".utf8))
        let cutOff = try folder.file(
            "cut-off.png", containing: Data(contentsOf: try folder.photo("whole.png")).prefix(60))
        let missing = folder.url.appending(path: "missing.jpg")

        let failures = await editor.importMedia(from: [text, gif, damaged, cutOff, missing], onto: .page)

        #expect(failures.map(\.fileName) == [
            "notes.txt", "animation.gif", "damaged.jpg", "cut-off.png", "missing.jpg",
        ])
        #expect(failures.map { $0.error as? ImportError } == [
            .unsupportedFormat, .unsupportedFormat, .unreadableFile, .unreadableFile, .unreadableFile,
        ])
        #expect(editor.project == before)
    }

    @Test func aGoodFileIsImportedEvenIfAnotherOneFails() async throws {
        let text = try folder.file("notes.txt", containing: Data("hello".utf8))
        let photo = try folder.photo("a.png", color: .green)

        let failures = await editor.importMedia(from: [text, photo], onto: .frame(editor.project.frames[2].id))

        #expect(failures.map(\.fileName) == ["notes.txt"])
        #expect(try await exportedPage()[540, 1560].isClose(to: .green))
    }

    @Test func aPageWithoutEmptyFramesReportsThatThereIsNoRoom() async throws {
        let photo = try folder.photo("a.png")
        #expect(await editor.importMedia(from: [photo, photo, photo], onto: .page).isEmpty)
        let full = editor.project

        let failures = await editor.importMedia(from: [photo], onto: .page)

        #expect(failures.map { $0.error as? ImportError } == [.noEmptyFrame])
        #expect(editor.project == full)
    }

    @Test func originalsAreNoLongerNeededAfterImport() async throws {
        let photo = try folder.photo("a.png", color: .green)
        _ = await editor.importMedia(from: [photo], onto: .page)

        try FileManager.default.removeItem(at: photo)

        #expect(try await exportedPage()[540, 360].isClose(to: .green))
    }
}
