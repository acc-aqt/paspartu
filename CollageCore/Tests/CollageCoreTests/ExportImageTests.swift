import CollageCore
import CoreGraphics
import CoreImage
import CoreVideo
import Foundation
import ImageIO
import Testing

@MainActor @Suite struct ExportImageTests {
    let folder: TestFolder
    let editor: Editor

    init() throws {
        folder = try TestFolder()
        editor = Editor()
    }

    @Test(arguments: [
        (ImageFormat.jpg, ImageScale.x1, "public.jpeg", 1080, 1920), (.jpg, .x2, "public.jpeg", 2160, 3840),
        (.png, .x1, "public.png", 1080, 1920), (.png, .x2, "public.png", 2160, 3840),
    ])
    func exportsInTheChosenFormatAndSize(
        format: ImageFormat, scale: ImageScale, type: String, width: Int, height: Int
    ) async throws {
        _ = await editor.importMedia(from: [try folder.photo("a.png", color: .grey)], onto: .page)
        let output = folder.url.appending(path: "out")

        try await editor.exportImage(format: format, scale: scale, to: output)

        let source = try #require(CGImageSourceCreateWithURL(output as CFURL, nil))
        #expect(CGImageSourceGetType(source) as String? == type)
        let page = try Pixels(file: output)
        #expect((page.width, page.height) == (width, height))
        let factor = scale.rawValue
        #expect(page[540 * factor, 360 * factor].isClose(to: .grey, tolerance: 1))
        #expect(page[30 * factor, 360 * factor].isClose(to: .white, tolerance: 1))
    }

    @Test func emptyFramesAreLeftOut() async throws {
        let output = folder.url.appending(path: "out.png")

        try await editor.exportImage(format: .png, scale: .x1, to: output)

        let page = try Pixels(file: output)
        for y in [360, 960, 1560] { #expect(page[540, y] == .white) }
    }

    @Test func marginsAndGapsAreExactInTheExport() async throws {
        let photo = try folder.photo("a.png", color: .blue)
        _ = await editor.importMedia(from: [photo, photo, photo], onto: .page)
        let output = folder.url.appending(path: "out.png")

        try await editor.exportImage(format: .png, scale: .x2, to: output)

        let page = try Pixels(file: output)
        let blueColumns = (0..<page.width).filter { page[$0, 720] != .white }
        let whiteRows = (0..<page.height).filter { page[1080, $0] == .white }
        #expect(blueColumns == Array(136..<2024))
        #expect(whiteRows == Array(0..<136) + Array(1304..<1336) + Array(2504..<2536) + Array(3704..<3840))
    }

    @Test func aTwoTimesExportUsesTheDetailOfALargePhoto() async throws {
        // 1888 px is the frame's width at 2x, so every 2 px stripe is one 2 px stripe in the export.
        let photo = try folder.photo("stripes.png", width: 1888, height: 1168, color: .white) { context in
            for x in stride(from: 0, to: 1888, by: 4) {
                context.fill(CGRect(x: x, y: 0, width: 2, height: 1168), with: .blue)
            }
        }
        _ = await editor.importMedia(from: [photo], onto: .page)
        let output = folder.url.appending(path: "out.png")

        try await editor.exportImage(format: .png, scale: .x2, to: output)

        let page = try Pixels(file: output)
        #expect((136..<144).map { page[$0, 700].isClose(to: .blue) } == [true, true, false, false, true, true, false, false])
    }

    @Test func aFailedExportLeavesNoFileAndKeepsAnExistingOne() async throws {
        _ = await editor.importMedia(from: [try folder.photo("a.png")], onto: .page)
        let media = try #require(editor.project.frames[0].media)
        try FileManager.default.removeItem(at: editor.mediaStore.url(for: media))
        let target = try TestFolder()
        let existing = try target.file("old.png", containing: Data("old".utf8))

        await #expect(throws: (any Error).self) {
            try await editor.exportImage(format: .png, scale: .x1, to: target.url.appending(path: "new.png"))
        }
        await #expect(throws: (any Error).self) {
            try await editor.exportImage(format: .png, scale: .x1, to: existing)
        }

        #expect(target.contents == ["old.png"])
        #expect(try Data(contentsOf: existing) == Data("old".utf8))
    }

    @Test func aFolderOrFileThatCannotBeWrittenIsReported() async throws {
        let target = try TestFolder()
        let old = try target.file("old.png", containing: Data("old".utf8))
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: old.path)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: old.path) }

        for name in ["old.png", "missing/new.png"] {
            await #expect(throws: ExportError.destinationNotWritable) {
                try await editor.exportImage(format: .png, scale: .x1, to: target.url.appending(path: name))
            }
        }

        #expect(target.contents == ["old.png"])
        #expect(try Data(contentsOf: old) == Data("old".utf8))
    }

    @Test func aFullDiskIsReported() async throws {
        let disk = try FullDisk(freeBytes: 10_000)

        await #expect(throws: ExportError.diskFull) {
            try await editor.exportImage(format: .png, scale: .x2, to: disk.url.appending(path: "new.png"))
        }

        #expect(try FileManager.default.contentsOfDirectory(atPath: disk.url.path).filter { !$0.hasPrefix(".") || $0.hasSuffix(".partial") } == ["filler"])
    }

    /// AVFoundation reads BT.709 video with its own curve, in which sRGB grey 128 is about 116 (ADR 0001).
    @Test func videoFramesUseTheBT709CurveOfAVFoundation() throws {
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(nil, 1080, 1920, kCVPixelFormatType_32BGRA, [
            kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary,
        ] as CFDictionary, &buffer)
        let output = try #require(buffer)
        let grey = CIImage(color: CIColor(cgColor: RGB.grey.cgColor)).cropped(to: CGRect(x: 0, y: 0, width: 300, height: 200))

        PageRenderer.shared.render(editor.project, images: [editor.project.frames[0].id: grey], into: output)

        CVPixelBufferLockBaseAddress(output, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(output, .readOnly) }
        let bytes = try #require(CVPixelBufferGetBaseAddress(output)).assumingMemoryBound(to: UInt8.self)
        let rowLength = CVPixelBufferGetBytesPerRow(output)
        #expect(abs(Int(bytes[360 * rowLength + 540 * 4]) - 116) <= 2)
        #expect(bytes[960 * rowLength + 540 * 4] == 255)
        // Without this, the page gets darker on screen as soon as it is played.
        let attachment = CVBufferCopyAttachment(output, kCVImageBufferCGColorSpaceKey, nil)
        #expect(attachment as! CGColorSpace? == CGColorSpace(name: CGColorSpace.coreMedia709))
    }
}
