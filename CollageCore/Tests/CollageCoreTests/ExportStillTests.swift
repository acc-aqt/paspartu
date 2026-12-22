import AVFoundation
import CollageCore
import Testing

/// Exports one video frame of a page with clips as an image.
@MainActor @Suite(.serialized) struct ExportStillTests {
    let folder: TestFolder
    let editor = Editor()

    init() throws {
        folder = try TestFolder()
    }

    private func add(_ clip: TestClip, name: String = "\(UUID().uuidString).mov") async throws {
        let file = try await folder.clip(name, clip)
        #expect(await editor.importMedia(from: [file], onto: .page).isEmpty)
    }

    private func still(at time: TimeInterval, scale: ImageScale = .x1) async throws -> Pixels {
        let output = folder.url.appending(path: "still.png")
        try await editor.exportImage(format: .png, scale: scale, at: time, to: output)
        return try Pixels(file: output)
    }

    @Test func showsExactlyTheFrameAtThePlayhead() async throws {
        let long: [RGB] = [.red, .green, .blue]
        try await add(TestClip(pictures: long.map(Quarters.plain), secondsPerPicture: 0.5))
        try await add(TestClip(pictures: [.plain(.blue), .plain(.red)], secondsPerPicture: 0.3))

        // The clip's own frames are at multiples of 0.075 s and 0.033 s after them, so its colors change at 0.525 s and
        // 1.008 s. The last time is the very end, which shows the last frame.
        for (time, first, second) in [
            (0.0, RGB.red, RGB.blue), (0.29, .red, .blue), (0.3, .red, .red), (0.52, .red, .red), (0.54, .green, .red),
            (0.65, .green, .blue), (1, .green, .red), (1.04, .blue, .red), (1.5, .blue, .blue),
        ] {
            let page = try await still(at: time)
            #expect(page[540, 360].isClose(to: first), "long clip at \(time)")
            #expect(page[540, 960].isClose(to: second), "looping clip at \(time)")
            #expect(page[540, 1560] == .white, "empty frames are left out")
        }
    }

    @Test func atTwoTimesPhotosHaveTheirFullDetail() async throws {
        try await add(TestClip(pictures: [.mixed], secondsPerPicture: 0.2))
        // 1888 px is the frame's width at 2x, so every 2 px stripe is one 2 px stripe in the export.
        let photo = try folder.photo("stripes.png", width: 1888, height: 1168, color: .white) { context in
            for x in stride(from: 0, to: 1888, by: 4) {
                context.fill(CGRect(x: x, y: 0, width: 2, height: 1168), with: .blue)
            }
        }
        _ = await editor.importMedia(from: [photo], onto: .page)

        let page = try await still(at: 0.1, scale: .x2)

        #expect((page.width, page.height) == (2160, 3840))
        #expect((136..<144).map { page[$0, 1920].isClose(to: .blue) } == [true, true, false, false, true, true, false, false])
        #expect((136..<144).map { page[$0, 1920].isClose(to: .white) } == [false, false, true, true, false, false, true, true])
        #expect(page[500, 400].isClose(to: .red) && page[1600, 400].isClose(to: .green))
        #expect(page[500, 1000].isClose(to: .blue) && page[1600, 1000].isClose(to: .grey))
    }

    @Test(arguments: [ImageScale.x1, .x2])
    func matchesThePreviewAlsoForHDRAndTurnedClips(scale: ImageScale) async throws {
        try await add(TestClip(pictures: [.mixed, .plain(.green)], secondsPerPicture: 0.5, rotation: 90))
        try await add(TestClip(pictures: [.mixed, .plain(.grey)], secondsPerPicture: 0.35, codec: .hevc, isHLG: true))
        _ = await editor.importMedia(from: [try folder.photo("a.png", color: .grey)], onto: .page)

        let preview = try await editor.makeRendition(for: .preview)

        // The first frame matters: AVFoundation alone would leave it unconverted (ADR 0001).
        for time in [0, 0.4, 0.9] {
            let (shown, exported) = (try await preview.page(at: time), try await still(at: time, scale: scale))
            let factor = scale.rawValue
            for y in stride(from: 50, to: 1920, by: 80) {
                for x in stride(from: 40, to: 1080, by: 80) where abs(x - 540) > 20 {
                    let (a, b) = (shown[x, y], exported[x * factor, y * factor])
                    #expect(b.isClose(to: a, tolerance: 4), "(\(x), \(y)) at \(time): \(b) instead of \(a)")
                }
            }
        }
    }

    @Test func aMissingClipIsNamedAndLeavesNoFile() async throws {
        try await add(TestClip(), name: "Beach.mov")
        try FileManager.default.removeItem(at: editor.mediaStore.url(for: #require(editor.project.frames[0].media)))

        #expect(try await failedExport() == .unreadableMedia(name: "Beach"))
    }

    /// AVFoundation doesn't always tell which clip it was.
    @Test func aDamagedClipIsReportedAndLeavesNoFile() async throws {
        try await add(TestClip(), name: "Beach.mov")
        try damage(#require(editor.project.frames[0].media))
        let expected: [ExportError] = [.unreadableMedia(name: "Beach"), .unreadableMedia(name: nil)]

        #expect(expected.contains(try await failedExport()))
        try await add(TestClip(), name: "Good.mov")
        #expect(expected.contains(try await failedExport()))
    }

    /// Overwrites the pictures but keeps the index, so the file still opens.
    private func damage(_ media: Media) throws {
        let file = editor.mediaStore.url(for: media)
        var data = try Data(contentsOf: file)
        let start = try #require(data.range(of: Data("mdat".utf8))).upperBound + 8
        let end = try #require(data.range(of: Data("moov".utf8))).lowerBound - 4
        data.resetBytes(in: start..<end)
        try data.write(to: file)
    }

    private func failedExport() async throws -> ExportError {
        let target = try TestFolder()
        let error = await #expect(throws: ExportError.self) {
            try await editor.exportImage(format: .jpg, scale: .x1, to: target.url.appending(path: "out.jpg"))
        }
        #expect(target.contents.isEmpty)
        return try #require(error)
    }
}
