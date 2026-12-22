import AVFoundation
import CollageCore
import Testing

@MainActor @Suite(.serialized) struct RenditionTests {
    let folder: TestFolder
    let editor = Editor()

    init() throws {
        folder = try TestFolder()
    }

    private func add(_ clip: TestClip, name: String = "\(UUID().uuidString).mov") async throws {
        let file = try await folder.clip(name, clip)
        #expect(await editor.importMedia(from: [file], onto: .page).isEmpty)
    }

    @Test func shorterClipsLoopUntilTheLongestOneEnds() async throws {
        try await add(TestClip(pictures: [.plain(.red), .plain(.green), .plain(.blue), .plain(.grey)], secondsPerPicture: 0.5))
        try await add(TestClip(pictures: [.plain(.blue), .plain(.red)], secondsPerPicture: 0.4))

        let rendition = try await editor.makeRendition()

        #expect(rendition.composition.duration.seconds == 2)
        let long: [RGB] = [.red, .green, .blue, .grey]
        let short: [RGB] = [.blue, .red]
        for time in stride(from: 0.15, to: 2, by: 0.2) {
            let page = try await rendition.page(at: time)
            #expect(page[540, 360].isClose(to: long[Int(time / 0.5)]), "long clip at \(time)")
            #expect(page[540, 960].isClose(to: short[Int(time / 0.4) % 2]), "short clip at \(time)")
        }
        let last = try await rendition.page(at: 2 - 1.0 / 30)
        #expect(last[540, 360].isClose(to: .grey))
        #expect(last[540, 960].isClose(to: .blue) || last[540, 960].isClose(to: .red))
    }

    @Test(arguments: [0, 90, 180, 270], [AVVideoCodecType.h264, .hevc])
    func clipsAreUpright(rotation: Int, codec: AVVideoCodecType) async throws {
        try await add(TestClip(
            pictures: [.mixed], secondsPerPicture: 0.1, size: CGSize(width: 320, height: 200), codec: codec,
            rotation: rotation))

        let page = try await editor.makeRendition().page(at: 0)

        #expect(page[200, 150].isClose(to: .red))
        #expect(page[880, 150].isClose(to: .green))
        #expect(page[200, 570].isClose(to: .blue))
        #expect(page[880, 570].isClose(to: .grey))
    }

    @Test func colorsMatchTheStillPage() async throws {
        let colors: [RGB] = [.grey, RGB(red: 230, green: 160, blue: 120), RGB(red: 20, green: 40, blue: 60)]
        for color in colors {
            let editor = Editor()
            let clip = try await folder.clip(
                "\(UUID().uuidString).mov", TestClip(pictures: [.plain(color)], secondsPerPicture: 0.1))
            let photo = try folder.photo("\(UUID().uuidString).png", color: color)
            _ = await editor.importMedia(from: [clip], onto: .page)
            _ = await editor.importMedia(from: [photo], onto: .page)

            let page = try await editor.makeRendition().page(at: 0)

            #expect(page[540, 360].isClose(to: color, tolerance: 3), "clip")
            #expect(page[540, 960].isClose(to: color, tolerance: 2), "photo")
            #expect(page[30, 960] == .white)
        }
    }

    @Test func anHDRClipIsConvertedAndLeavesTheRestOfThePageAlone() async throws {
        let colors = [RGB(red: 128, green: 128, blue: 128), RGB(red: 190, green: 120, blue: 90), RGB(red: 60, green: 90, blue: 160)]
        let clip = TestClip(
            pictures: [Quarters(topLeft: colors[0], topRight: colors[1], bottomLeft: colors[2], bottomRight: colors[0])],
            secondsPerPicture: 0.2, codec: .hevc, isHLG: true)
        try await add(clip)
        _ = await editor.importMedia(from: [try folder.photo("a.png", color: .grey)], onto: .page)
        let media = try #require(editor.project.frames[0].media)
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: editor.mediaStore.url(for: media)))
        generator.dynamicRangePolicy = .forceSDR
        let systemConversion = try Pixels(try await generator.image(at: .zero).image)

        let page = try await editor.makeRendition().page(at: 0)

        for ((x, y), (systemX, systemY)) in zip([(200, 150), (880, 150), (200, 570)], [(80, 45), (240, 45), (80, 135)]) {
            // An unconverted picture would be about 40 off.
            #expect(page[x, y].isClose(to: systemConversion[systemX, systemY], tolerance: 14))
        }
        #expect(page[540, 960].isClose(to: .grey, tolerance: 2))
        #expect(page[30, 360] == .white)
    }

    @Test func emptyFramesAreLeftOutExceptInTheEditor() async throws {
        try await add(TestClip(secondsPerPicture: 0.1))

        #expect(try await editor.makeRendition().page(at: 0)[540, 960] == .white)
        let preview = try await editor.makeRendition(for: .preview).page(at: 0)
        #expect(preview[540, 960].isClose(to: RGB(red: 230, green: 230, blue: 230), tolerance: 2))
    }

    @Test func onlyTheFirstClipIsHeard() async throws {
        try await add(TestClip(secondsPerPicture: 0.5, sound: TestSound(seconds: 0.5)))
        let alone = try await editor.makeRendition().loudness(from: 0.1, to: 0.4)
        try await add(TestClip(secondsPerPicture: 1, sound: TestSound(seconds: 1)))

        let rendition = try await editor.makeRendition()

        #expect(alone > 0.1)
        #expect(abs(try await rendition.loudness(from: 0.1, to: 0.4) - alone) < 0.01)
        #expect(abs(try await rendition.loudness(from: 0.6, to: 0.9) - alone) < 0.01, "the sound loops with its clip")
    }

    @Test(arguments: [
        TestSound(seconds: 0.3), TestSound(seconds: 1.5), TestSound(start: 0.5, seconds: 0.5),
        TestSound(seconds: 1, channels: 2), TestSound(seconds: 1, channels: 4), nil,
    ])
    func clipsWithUnusualSoundOrNonePlay(sound: TestSound?) async throws {
        try await add(TestClip(secondsPerPicture: 1, sound: sound))
        try await add(TestClip(secondsPerPicture: 2))

        let rendition = try await editor.makeRendition()

        #expect(rendition.composition.duration.seconds == 2)
        #expect(try await rendition.page(at: 1.5)[540, 360].isClose(to: .red))
        guard let sound else { return }
        // The sound keeps its place in the clip in both rounds.
        for round in [0.0, 1.0] {
            for time in [0.1, 0.4, 0.6, 0.8] {
                let isHeard = time > sound.start && time < sound.start + sound.seconds
                let loudness = try await rendition.loudness(from: round + time, to: round + time + 0.05)
                #expect((loudness > 0.05) == isHeard, "at \(round + time)")
            }
        }
    }

    @Test func aMissingClipStopsTheExportButNotThePreview() async throws {
        try await add(TestClip(secondsPerPicture: 0.1))
        try await add(TestClip(pictures: [.plain(.blue)], secondsPerPicture: 0.1))
        let media = try #require(editor.project.frames[0].media)
        try FileManager.default.removeItem(at: editor.mediaStore.url(for: media))

        await #expect(throws: (any Error).self) { try await editor.makeRendition() }
        #expect(try await editor.makeRendition(for: .preview).page(at: 0)[540, 960].isClose(to: .blue))
    }

    @Test func aFrameInFrontOfAClipCoversIt() async throws {
        try await add(TestClip(pictures: [.plain(.red)], secondsPerPicture: 0.1))
        _ = await editor.importMedia(from: [try folder.photo("a.png", color: .grey)], onto: .page)
        try await add(TestClip(pictures: [.plain(.blue)], secondsPerPicture: 0.1))
        let frames = editor.project.frames
        editor.perform(.setFrameRects([
            frames[1].id: CGRect(x: 300, y: 300, width: 400, height: 400),
            frames[2].id: CGRect(x: 600, y: 600, width: 400, height: 400),
        ]))

        let page = try await editor.makeRendition().page(at: 0)

        #expect(page[200, 200].isClose(to: .red))
        #expect(page[400, 400].isClose(to: .grey))
        #expect(page[650, 650].isClose(to: .blue))
    }
}

extension Rendition {
    /// The page as sRGB pixels, converted by the system from the color space of the video frame.
    func page(at seconds: Double) async throws -> Pixels {
        let generator = AVAssetImageGenerator(asset: composition)
        generator.videoComposition = videoComposition
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        return try Pixels(try await generator.image(at: CMTime(seconds: seconds, preferredTimescale: 600)).image)
    }

    /// Root mean square of the mixed sound, where 1 is the loudest possible.
    func loudness(from start: Double, to end: Double) async throws -> Double {
        let samples = try await sound(from: start, to: end)
        let squares = samples.reduce(0) { $0 + Double($1 * $1) }
        return samples.isEmpty ? 0 : (squares / Double(samples.count)).squareRoot()
    }

    /// Samples of the left channel of the mixed sound at 48 kHz.
    func sound(from start: Double = 0, to end: Double? = nil) async throws -> [Float] {
        let reader = try AVAssetReader(asset: composition)
        let tracks = try await composition.loadTracks(withMediaType: .audio)
        let output = AVAssetReaderAudioMixOutput(audioTracks: tracks, audioSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 2,
            AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false,
        ])
        output.audioMix = audioMix
        reader.add(output)
        reader.timeRange = CMTimeRange(
            start: CMTime(seconds: start, preferredTimescale: 48_000),
            end: end.map { CMTime(seconds: $0, preferredTimescale: 48_000) } ?? composition.duration)
        try #require(reader.startReading())
        var samples: [Float] = []
        while let sample = await output.nextSample(), let block = sample.dataBuffer {
            samples += try block.dataBytes().withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        }
        if reader.status == .failed, let error = reader.error { throw error }
        return stride(from: 0, to: samples.count, by: 2).map { samples[$0] }
    }
}
