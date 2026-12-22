import AVFoundation
import CollageCore
import Testing

/// Trim, end behavior and duration as they look and sound in exported files and in the preview.
@MainActor @Suite(.serialized) struct EndBehaviorTests {
    let folder: TestFolder
    let editor = Editor()

    init() throws {
        folder = try TestFolder()
    }

    private func add(_ clip: TestClip) async throws -> Frame.ID {
        let file = try await folder.clip("\(UUID().uuidString).mov", clip)
        let empty = try #require(editor.project.frames.first { $0.media == nil }).id
        #expect(await editor.importMedia(from: [file], onto: .frame(empty)).isEmpty)
        return empty
    }

    private func trim(_ frame: Frame.ID, _ start: Double, _ end: Double) {
        editor.perform([.trimClip(in: frame, .start, to: start), .trimClip(in: frame, .end, to: end)])
    }

    private func export() async throws -> VideoFile {
        let output = folder.url.appending(path: "\(UUID().uuidString).mp4")
        try await editor.exportVideo(to: output)
        return VideoFile(output)
    }

    private func loudness(_ samples: [Float], from start: Double, to end: Double) -> Float {
        samples.prefix(Int(end * 48_000)).dropFirst(Int(start * 48_000)).map(abs).max() ?? 0
    }

    @Test func loopingRepeatsTheTrimmedPartWithItsSound() async throws {
        // The sound plays while the clip is green.
        let frame = try await add(TestClip(
            pictures: [.plain(.red), .plain(.green), .plain(.blue)], secondsPerPicture: 0.5,
            sound: TestSound(start: 0.5, seconds: 0.5)))
        trim(frame, 0.3, 1.2)
        editor.perform(.setDuration(2.5))

        let video = try await export()

        #expect(try await video.properties().seconds == 2.5)
        let sound = try await video.sound()
        for round in [0, 0.9, 1.8] {
            for (time, color) in [(0.05, RGB.red), (0.15, .red), (0.25, .green), (0.6, .green), (0.75, .blue), (0.85, .blue)]
            where round + time < 2.5 {
                #expect(try await video.page(at: round + time)[540, 360].isClose(to: color), "at \(round + time)")
                let isLoud = loudness(sound, from: round + time - 0.02, to: round + time + 0.02) > 0.05
                #expect(isLoud == (color == .green), "at \(round + time)")
            }
        }
    }

    /// Every source frame has its own grey. Source frames start 0, 20, 45, 65, 90, 110... ticks of 1/600 s after the
    /// beginning, and the trimmed part ends at a multiple of 20 ticks.
    @Test(arguments: [15, 16, 17, 18, 19, 20, 21, 22, 23, nil])
    func holdingShowsExactlyTheLastFrame(endFrame: Int?) async throws {
        let levels = (0..<100).map { 20 + 2 * $0 }
        let frame = try await add(TestClip(
            pictures: levels.map { .plain(RGB(red: $0, green: $0, blue: $0)) }, secondsPerPicture: 1.0 / 120))
        let end = endFrame.map { $0 * 20 } ?? 500
        editor.perform([
            .trimClip(in: frame, .end, to: Double(end) / 600), .setEndBehavior(of: frame, .holdLastFrame), .setDuration(1.5),
        ])
        let starts: [Int] = (0..<50).flatMap { [45 * $0, 45 * $0 + 20] }
        let lastStart = try #require(starts.last { $0 < end })
        let expected = levels[lastStart / 5]

        let exported = try await export().colors(x: 540, y: 360).map(\.green)
        let preview = try await editor.makeRendition(for: .preview)

        let firstHeld = (end + 19) / 20
        #expect(exported.count == 45)
        #expect(exported[firstHeld...].allSatisfy { abs($0 - expected) <= 4 }, "\(exported), expected \(expected)")
        for page in [firstHeld, 44] {
            let shown = try await preview.page(at: Double(page) / 30)[540, 360].green
            #expect(abs(shown - expected) <= 4, "previewed frame \(page): \(shown), expected \(expected)")
        }
        // Before that, the clip plays as usual.
        #expect(exported[10] < expected - 20)
    }

    @Test func aHeldClipIsSilentAndNeverBlank() async throws {
        let frame = try await add(TestClip(
            pictures: [.plain(.red), .plain(.green)], secondsPerPicture: 0.5, sound: TestSound(seconds: 1)))
        trim(frame, 0, 0.8)
        editor.perform([.setEndBehavior(of: frame, .holdLastFrame), .setDuration(2)])

        let video = try await export()

        let sound = try await video.sound()
        #expect(loudness(sound, from: 0.6, to: 0.75) > 0.1)
        #expect(loudness(sound, from: 0.85, to: 2) < 0.01)
        let colors = try await video.colors(x: 540, y: 360)
        #expect(colors.count == 60)
        // The first green source frame starts at 0.525 s.
        for (page, color) in colors.enumerated() { #expect(color.isClose(to: page < 16 ? .red : .green), "frame \(page)") }
    }

    @Test func aHeldHDRClipKeepsItsColors() async throws {
        let frame = try await add(TestClip(
            pictures: [.mixed], secondsPerPicture: 0.6, codec: .hevc, rotation: 90, isHLG: true))
        editor.perform([.setEndBehavior(of: frame, .holdLastFrame), .setDuration(1.5)])

        let video = try await export()

        let (playing, held) = (try await video.page(at: 0.3), try await video.page(at: 1.3))
        for (x, y) in [(200, 150), (880, 150), (200, 570), (880, 570)] {
            #expect(held[x, y].isClose(to: playing[x, y], tolerance: 2))
        }
    }

    @Test func aShorterDurationCutsClipsOff() async throws {
        _ = try await add(TestClip(
            pictures: [.plain(.red), .plain(.green), .plain(.blue)], secondsPerPicture: 0.6, sound: TestSound(seconds: 1.8)))
        editor.perform(.setDuration(1))

        let video = try await export()

        #expect(try await video.properties().seconds == 1)
        #expect(try await video.page(at: 0.95)[540, 360].isClose(to: .green))
    }

    /// The longest clip has an end behavior too, for when the project is longer.
    @Test func withALongerDurationEveryClipFollowsItsEndBehavior() async throws {
        let long = try await add(TestClip(pictures: [.plain(.red), .plain(.green)], secondsPerPicture: 0.5))
        _ = try await add(TestClip(pictures: [.plain(.blue), .plain(.grey)], secondsPerPicture: 0.4))
        editor.perform([.setEndBehavior(of: long, .holdLastFrame), .setDuration(2)])

        let video = try await export()

        for time in [1.1, 1.3, 1.7, 1.95] {
            let page = try await video.page(at: time)
            #expect(page[540, 360].isClose(to: .green), "held at \(time)")
            #expect(page[540, 960].isClose(to: Int(time / 0.4) % 2 == 0 ? .blue : .grey), "looping at \(time)")
        }
    }

    @Test func anExportedImageFollowsTrimEndBehaviorAndDuration() async throws {
        let held = try await add(TestClip(
            pictures: [.plain(.red), .plain(.green), .plain(.blue)], secondsPerPicture: 0.6, codec: .hevc))
        let looping = try await add(TestClip(
            pictures: [.plain(.red), .plain(.green), .plain(.blue)], secondsPerPicture: 0.6))
        for frame in [held, looping] { trim(frame, 0.7, 1.5) }
        editor.perform([.setEndBehavior(of: held, .holdLastFrame), .setDuration(3)])

        for (time, first, second) in [(0.2, RGB.green, RGB.green), (0.7, .blue, .blue), (1, .blue, .green), (3, .blue, .blue)] {
            let output = folder.url.appending(path: "still.png")
            try await editor.exportImage(format: .png, scale: .x1, at: time, to: output)
            let page = try Pixels(file: output)
            #expect(page[540, 360].isClose(to: first), "held clip at \(time)")
            #expect(page[540, 960].isClose(to: second), "looping clip at \(time)")
        }
    }
}
