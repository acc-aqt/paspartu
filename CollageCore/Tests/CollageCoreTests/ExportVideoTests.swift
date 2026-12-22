import AVFoundation
import CollageCore
import Synchronization
import Testing

@MainActor @Suite(.serialized) struct ExportVideoTests {
    let folder: TestFolder
    /// Where exports go, so that a test sees every file that is left behind.
    let target: TestFolder
    let temporary: TestFolder
    let editor = Editor()
    var output: URL { target.url.appending(path: "out.mp4") }

    init() throws {
        folder = try TestFolder()
        target = try TestFolder()
        temporary = try TestFolder()
    }

    private func add(_ clip: TestClip) async throws {
        let file = try await folder.clip("\(UUID().uuidString).mov", clip)
        #expect(await editor.importMedia(from: [file], onto: .page).isEmpty)
    }

    private func export(progress: Progress = Progress()) async throws -> VideoFile {
        try await editor.exportVideo(to: output, progress: progress, temporaryRoot: temporary.url)
        return VideoFile(output)
    }

    @Test func theFileHasThePropertiesOfAStory() async throws {
        try await add(TestClip(secondsPerPicture: 0.5, sound: TestSound(seconds: 0.5)))

        let video = try await export()

        #expect(try await video.properties() == VideoFile.Properties(
            size: CGSize(width: 1080, height: 1920), codec: "'avc1'", framesPerSecond: 30, seconds: 0.5,
            primaries: "ITU_R_709_2", curve: "ITU_R_709_2", matrix: "ITU_R_709_2", audioCodecs: ["'aac '"]))
        #expect(try await video.frameTimes() == (0..<15).map(Double.init))
        let parts = try video.parts()
        #expect(try #require(parts.firstIndex(of: "moov")) < #require(parts.firstIndex(of: "mdat")), "\(parts)")
        #expect(target.contents == ["out.mp4"])
        #expect(temporary.contents.isEmpty)
    }

    @Test func clipsLoopAndStayInTheirPlaceAndOrder() async throws {
        let long: [RGB] = [.red, .green, .blue, .grey]
        let short: [RGB] = [.blue, .red]
        try await add(TestClip(pictures: long.map(Quarters.plain), secondsPerPicture: 0.5))
        try await add(TestClip(pictures: short.map(Quarters.plain), secondsPerPicture: 0.4))
        _ = await editor.importMedia(from: [try folder.photo("a.png", color: .grey)], onto: .page)
        let photo = editor.project.frames[2].id
        editor.perform(.setFrameRects([photo: CGRect(x: 301, y: 501, width: 400, height: 300)]))

        let video = try await export()

        #expect(try await video.properties().seconds == 2)
        for time in stride(from: 0.15, to: 2, by: 0.2) {
            let page = try await video.page(at: time)
            #expect(page[540, 200].isClose(to: long[Int(time / 0.5)]), "long clip at \(time)")
            #expect(page[540, 1100].isClose(to: short[Int(time / 0.4) % 2]), "short clip at \(time)")
            #expect(page[540, 640].isClose(to: .grey), "photo in front")
            #expect(page[30, 200].isClose(to: .white, tolerance: 2))
        }
        // Around x = 301 and 701 in the row through the photo, and x = 68 and 1012 beside it.
        let page = try await video.page(at: 0.15)
        func isPhoto(_ x: Int) -> Bool { page[x, 600].isClose(to: .grey, tolerance: 30) }
        #expect(!isPhoto(298) && isPhoto(303) && isPhoto(698) && !isPhoto(703))
        func isPage(_ x: Int) -> Bool { page[x, 200].isClose(to: .white, tolerance: 30) }
        #expect(isPage(65) && !isPage(70) && !isPage(1009) && isPage(1014))
    }

    @Test func aPageWithoutSoundExportsToo() async throws {
        try await add(TestClip(secondsPerPicture: 0.2))

        let properties = try await export().properties()

        #expect(properties.seconds == 0.2)
        #expect(properties.audioCodecs == [])
    }

    @Test func progressGrowsWithTheWrittenFrames() async throws {
        try await add(TestClip(secondsPerPicture: 3))
        let progress = Progress()
        let steps = Mutex<[Double]>([])
        let observation = progress.observe(\.fractionCompleted) { progress, _ in
            steps.withLock { $0.append(progress.fractionCompleted) }
        }

        _ = try await export(progress: progress)

        observation.invalidate()
        let seen = steps.withLock { $0 }
        #expect(seen == seen.sorted())
        #expect(seen.contains { $0 > 0.2 && $0 < 0.8 })
        #expect(progress.isFinished)
        // 90 frames take much less than 3 s, and reports are at least 1/30 s apart.
        #expect(seen.count < 90, "\(seen.count)")
    }

    /// The clip is long enough that its sound has to wait for its picture.
    @Test(.timeLimit(.minutes(1)), arguments: [0.0, 0.3, 0.9])
    func cancellingLeavesNothingBehind(when fraction: Double) async throws {
        try await add(TestClip(secondsPerPicture: 10, sound: TestSound(seconds: 10)))
        let existing = try target.file("out.mp4", containing: Data("old".utf8))
        let progress = Progress()
        let task = Task { try await export(progress: progress) }
        while fraction > 0, progress.fractionCompleted < fraction { try await Task.sleep(for: .milliseconds(2)) }

        let start = ContinuousClock.now
        task.cancel()

        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(ContinuousClock.now - start < .seconds(1))
        #expect(target.contents == ["out.mp4"])
        #expect(try Data(contentsOf: existing) == Data("old".utf8))
        #expect(temporary.contents.isEmpty)
    }

    @Test func editingDuringAnExportDoesNotChangeIt() async throws {
        try await add(TestClip(pictures: [.plain(.red)], secondsPerPicture: 2))
        _ = await editor.importMedia(from: [try folder.photo("a.png", color: .grey)], onto: .page)
        let blue = try await folder.clip("blue.mov", TestClip(pictures: [.plain(.blue)], secondsPerPicture: 4))
        let frames = editor.project.frames

        let export = Task { try await export() }
        await Task.yield()
        // Right away, while the export still decodes the photo.
        editor.perform(.setFrameRects([frames[1].id: frames[2].rect]))
        #expect(await editor.importMedia(from: [blue], onto: .frame(frames[0].id)).isEmpty)
        let video = try await export.value

        #expect(try await video.properties().seconds == 2)
        for time in [0, 1.9] {
            let page = try await video.page(at: time)
            #expect(page[540, 360].isClose(to: .red))
            #expect(page[540, 960].isClose(to: .grey))
            #expect(page[540, 1560].isClose(to: .white))
        }
    }

    @Test func movingTheProjectDuringAnExportDoesNotStopIt() async throws {
        try await add(TestClip(secondsPerPicture: 8))
        for _ in 0..<2 { try await add(TestClip(pictures: [.plain(.blue)], secondsPerPicture: 0.4, sound: TestSound(seconds: 0.4))) }
        let package = folder.url.appending(path: "Story.paspartu")
        try ProjectPackage.save(editor.project, mediaStore: editor.mediaStore, to: package)
        let opened = try ProjectPackage.open(package)
        let reopened = Editor(project: opened.project, mediaStore: opened.mediaStore)
        let progress = Progress()

        let export = Task { try await reopened.exportVideo(to: output, progress: progress, temporaryRoot: temporary.url) }
        while progress.fractionCompleted < 0.05 { try await Task.sleep(for: .milliseconds(1)) }
        let moved = folder.url.appending(path: "Moved.paspartu")
        try FileManager.default.moveItem(at: package, to: moved)
        reopened.mediaStore.use(package: moved)
        #expect(progress.fractionCompleted < 0.5)

        try await export.value
        let last = try await VideoFile(output).page(at: 7.9)
        #expect(last[540, 360].isClose(to: .red))
        #expect(last[540, 960].isClose(to: .blue))
    }

    /// Another copy of the app does this when it starts.
    @Test func cleaningUpLeftoversDoesNotDisturbAnExport() async throws {
        try await add(TestClip(secondsPerPicture: 5))
        let progress = Progress()
        let export = Task { try await export(progress: progress) }
        while progress.fractionCompleted < 0.05 { try await Task.sleep(for: .milliseconds(1)) }

        MediaStore.removeLeftovers(in: temporary.url)

        #expect(try await export.value.properties().seconds == 5)
    }

    @Test func exportedFramesMatchThePreview() async throws {
        try await add(TestClip(pictures: [.mixed, .plain(.green)], secondsPerPicture: 0.5, rotation: 90))
        try await add(TestClip(pictures: [.mixed, .plain(.grey)], secondsPerPicture: 0.35, codec: .hevc, isHLG: true))
        let photo = try folder.photo("a.png", width: 1000, height: 600, color: .grey) { context in
            for x in stride(from: 0, to: 1000, by: 100) {
                context.fill(CGRect(x: x, y: 0, width: 50, height: 600), with: x.isMultiple(of: 200) ? .red : .blue)
            }
        }
        _ = await editor.importMedia(from: [photo], onto: .page)

        let video = try await export()

        let preview = try await editor.makeRendition(for: .preview)
        for frame in [0, 10, 11, 21, 29] {
            let time = Double(frame) / 30
            let (shown, exported) = (try await preview.page(at: time), try await video.page(at: time))
            var total = 0
            var count = 0
            for y in stride(from: 1, to: 1920, by: 7) {
                for x in stride(from: 1, to: 1080, by: 7) {
                    let (a, b) = (shown[x, y], exported[x, y])
                    total += abs(a.red - b.red) + abs(a.green - b.green) + abs(a.blue - b.blue)
                    count += 3
                }
            }
            #expect(Double(total) / Double(count) < 2, "frame \(frame)")
        }
    }
}
