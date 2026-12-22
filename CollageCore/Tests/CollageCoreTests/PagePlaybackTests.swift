import AVFoundation
import CollageCore
import Testing

/// Reads the pages that the preview's player shows.
@MainActor @Suite(.serialized) struct PagePlaybackTests {
    let folder: TestFolder
    let editor = Editor()
    let preview: PagePreview
    var playback: PagePlayer { preview.playback }

    init() throws {
        folder = try TestFolder()
        preview = PagePreview(mediaStore: editor.mediaStore)
    }

    private func add(_ file: URL, to frame: Int) async {
        #expect(await editor.importMedia(from: [file], onto: .frame(editor.project.frames[frame].id)).isEmpty)
        preview.show(editor.project, scale: 0.5)
    }

    private func clip(_ colors: [RGB], secondsPerPicture: Double = 0.5) async throws -> URL {
        try await folder.clip("\(UUID().uuidString).mov", TestClip(
            pictures: colors.map(Quarters.plain), secondsPerPicture: secondsPerPicture))
    }

    private func wait(_ description: Comment, until condition: () async throws -> Bool) async throws {
        for _ in 0..<1000 {
            if try await condition() { return }
            try await Task.sleep(for: .milliseconds(5))
        }
        Issue.record(description)
    }

    /// Waits until the frames show these colors.
    private func expectPage(
        _ colors: [RGB], in otherPreview: PagePreview? = nil, _ sourceLocation: SourceLocation = #_sourceLocation
    ) async throws {
        let playback = (otherPreview ?? preview).playback
        var shown: [RGB] = []
        func makeOutput() -> AVPlayerItemVideoOutput {
            AVPlayerItemVideoOutput(pixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            ])
        }
        var output = makeOutput()
        var item: AVPlayerItem?
        var lastPage: CVPixelBuffer?
        for attempt in 1...1000 {
            // An output of a paused player sometimes doesn't get a picture, but a new one does. Player layers don't have
            // this problem.
            let isStuck = attempt.isMultiple(of: 100) || lastPage == nil && attempt.isMultiple(of: 50)
            if item !== playback.player?.currentItem || isStuck {
                item?.remove(output)
                output = makeOutput()
                item = playback.player?.currentItem
                item?.add(output)
                lastPage = nil
            }
            if let item, let page = output.copyPixelBuffer(forItemTime: item.currentTime(), itemTimeForDisplay: nil),
               page !== lastPage {
                lastPage = page
                let pixels = try Pixels(page)
                shown = [360, 960, 1560].map { pixels[540, $0] }
                if matches(shown, colors) { break }
            }
            try await Task.sleep(for: .milliseconds(5))
        }
        item?.remove(output)
        #expect(matches(shown, colors), "\(shown)", sourceLocation: sourceLocation)
    }

    private func matches(_ shown: [RGB], _ expected: [RGB]) -> Bool {
        !shown.isEmpty && zip(shown, expected).allSatisfy { $0.isClose(to: $1) }
    }

    private static let empty = RGB(red: 230, green: 230, blue: 230)

    @Test func aPageWithAClipIsShownPausedAtItsStart() async throws {
        await add(try folder.photo("a.png", color: .grey), to: 0)
        await add(try await clip([.red, .blue]), to: 1)

        try await expectPage([.grey, .red, Self.empty])

        #expect(playback.duration == 1)
        #expect(playback.time == 0)
        #expect(!playback.isPlaying)
    }

    @Test func scrubbingShowsTheExactFrameOfAllClips() async throws {
        await add(try await clip([.red, .blue, .green, .grey]), to: 0)
        await add(try await clip([.green, .grey], secondsPerPicture: 0.25), to: 1)
        try await expectPage([.red, .green])

        playback.startScrubbing()
        for step in 0...20 { playback.seek(to: Double(step) / 20 * 1.2) }
        playback.endScrubbing()

        try await expectPage([.green, .green])
        #expect(playback.time == 1.2)
        playback.seek(to: 5)
        #expect(playback.time == 2)
        try await expectPage([.grey, .grey])
    }

    @Test func editingWhilePausedKeepsThePositionAndThePlayer() async throws {
        await add(try await clip([.red, .blue]), to: 0)
        try await expectPage([.red])
        playback.seek(to: 0.8)
        try await expectPage([.blue])
        let player = playback.player

        await add(try folder.photo("a.png", color: .green), to: 1)

        try await expectPage([.blue, .green])
        #expect(playback.time == 0.8)
        #expect(playback.player === player)
    }

    @Test func editingAtTheEndStillShows() async throws {
        await add(try await clip([.red, .blue]), to: 0)
        try await expectPage([.red])
        playback.seek(to: 1)
        try await expectPage([.blue])

        await add(try folder.photo("a.png", color: .green), to: 1)

        try await expectPage([.blue, .green])
    }

    @Test func anotherClipKeepsThePositionUnlessThePageBecomesShorter() async throws {
        await add(try await clip([.red, .blue]), to: 0)
        try await expectPage([.red])
        playback.seek(to: 0.8)

        await add(try await clip([.green, .grey]), to: 1)
        try await expectPage([.blue, .grey])
        #expect(playback.time == 0.8)

        await add(try await clip([.green], secondsPerPicture: 0.3), to: 0)
        await add(try await clip([.red], secondsPerPicture: 0.3), to: 1)
        try await expectPage([.green, .red])
        #expect(abs(playback.time - 0.3) < 0.001)
        #expect(abs(playback.duration - 0.3) < 0.001)
    }

    @Test func editingWhilePlayingDoesNotStopIt() async throws {
        await add(try await clip([.red, .blue, .red, .blue]), to: 0)
        try await expectPage([.red])
        playback.play()
        try await wait("starts") { playback.time > 0.2 }

        await add(try folder.photo("a.png", color: .green), to: 1)
        await add(try await clip([.grey]), to: 2)
        try await expectPage([.blue, .green, .grey])

        #expect(playback.isPlaying)
        #expect(playback.time > 0.2)
        try await wait("plays on") { playback.time > 1.2 }
    }

    @Test func playbackStopsAtTheEndAndStartsAgainFromTheBeginning() async throws {
        await add(try await clip([.red, .blue], secondsPerPicture: 0.2), to: 0)
        try await expectPage([.red])

        playback.play()
        #expect(playback.isPlaying)
        try await wait("stops") { !playback.isPlaying }
        #expect(playback.time == playback.duration)
        try await expectPage([.blue])

        playback.togglePlayback()
        #expect(playback.time == 0)
        try await wait("plays again") { playback.time > 0.1 }
        playback.pause()
        #expect(!playback.isPlaying)
    }

    /// The export of the current frame uses the playhead.
    @Test func pausingPutsThePlayheadOnTheShownFrame() async throws {
        await add(try await clip([.red], secondsPerPicture: 3), to: 0)
        try await expectPage([.red])

        for _ in 0..<5 {
            playback.play()
            try await Task.sleep(for: .milliseconds(60))
            // The interface is busy, so the playhead falls behind.
            Self.blockMainThread(for: 0.15)
            playback.pause()

            let player = try #require(playback.player)
            try await Task.sleep(for: .milliseconds(100))
            let shown = Int((player.currentTime().seconds * 30 + 0.001).rounded(.down))
            #expect(Int((playback.time * 30 + 0.001).rounded(.down)) == shown)
        }
    }

    private static func blockMainThread(for seconds: TimeInterval) {
        Thread.sleep(forTimeInterval: seconds)
    }

    @Test func removingTheLastClipShowsTheStillPageAgain() async throws {
        await add(try await clip([.red]), to: 0)
        try await expectPage([.red])

        await add(try folder.photo("a.png", color: .green), to: 0)

        try await wait("still page") {
            guard playback.player == nil, let image = preview.image else { return false }
            return try Pixels(image)[270, 180].isClose(to: .green)
        }
        #expect(playback.duration == 0)
    }

    @Test func theLastOfManyQuickChangesIsShown() async throws {
        await add(try await clip([.red]), to: 0)
        try await expectPage([.red])
        let green = try folder.photo("a.png", color: .green)
        let blue = try folder.photo("b.png", color: .blue)

        for step in 0..<30 { await add(step.isMultiple(of: 2) ? green : blue, to: 1) }

        try await expectPage([.red, .blue])
    }

    @Test func aStillPreviewShowsClipsAtATime() async throws {
        _ = await editor.importMedia(from: [try await clip([.red, .blue])], onto: .frame(editor.project.frames[0].id))

        // The clip repeats after a second.
        for (time, color) in [(0.0, RGB.red), (0.8, .blue), (1.2, .red)] {
            preview.show(editor.project, scale: 0.5, clipTime: time)

            try await wait("clip at \(time)") {
                guard preview.showsAllMedia, let image = preview.image else { return false }
                return try Pixels(image)[270, 180].isClose(to: color)
            }
            #expect(playback.player == nil)
        }
    }

    @Test func movingAFrameWhilePausedShowsWithoutANewPlayer() async throws {
        await add(try await clip([.red, .blue]), to: 0)
        try await expectPage([.red, Self.empty])
        playback.seek(to: 0.8)
        let player = playback.player
        let frames = editor.project.frames

        editor.perform(.setFrameRects([frames[0].id: frames[1].rect, frames[1].id: frames[0].rect]))
        preview.show(editor.project, scale: 0.5)

        try await expectPage([Self.empty, .blue])
        #expect(playback.player === player)
        #expect(playback.time == 0.8)
    }

    @Test func aSeekWhileAnotherClipIsBeingAddedIsKept() async throws {
        await add(try await clip([.red, .blue]), to: 0)
        try await expectPage([.red])
        let old = playback.player

        await add(try await clip([.green, .grey]), to: 1)
        playback.seek(to: 0.8)

        try await expectPage([.blue, .grey])
        #expect(playback.player !== old)
        #expect(playback.time == 0.8)
    }

    @Test func anEditWhilePlayingIsStillThereAfterPausing() async throws {
        await add(try await clip([.red, .red, .red, .red]), to: 0)
        try await expectPage([.red])
        playback.play()
        try await wait("starts") { playback.time > 0.2 }
        let frames = editor.project.frames

        editor.perform(.setFrameRects([frames[0].id: frames[1].rect, frames[1].id: frames[0].rect]))
        preview.show(editor.project, scale: 0.5)
        playback.pause()

        try await expectPage([Self.empty, .red])
    }

    @Test func playbackEndsWithItsPreview() async throws {
        await add(try await clip([.red, .blue, .red, .blue]), to: 0)
        var closing: PagePreview? = PagePreview(mediaStore: editor.mediaStore)
        closing?.show(editor.project, scale: 0.5)
        try await wait("ready") { closing?.playback.player != nil }
        closing?.playback.play()
        weak let player = closing?.playback.player

        closing = nil

        try await wait("player is gone") { player == nil }
    }

    @Test func theClipsStillPlayAfterTheProjectIsMoved() async throws {
        for (frame, colors) in [[RGB.red, .blue, .green, .grey], [.green, .grey]].enumerated() {
            #expect(await editor.importMedia(
                from: [try await clip(colors)], onto: .frame(editor.project.frames[frame].id)).isEmpty)
        }
        let package = folder.url.appending(path: "Story.paspartu")
        try ProjectPackage.save(editor.project, mediaStore: editor.mediaStore, to: package)
        let opened = try ProjectPackage.open(package)
        let reopened = Editor(project: opened.project, mediaStore: opened.mediaStore)
        let preview = PagePreview(mediaStore: reopened.mediaStore)
        preview.show(reopened.project, scale: 0.5)
        try await expectPage([.red, .green], in: preview)

        let moved = folder.url.appending(path: "Moved.paspartu")
        try FileManager.default.moveItem(at: package, to: moved)
        reopened.mediaStore.use(package: moved)
        preview.playback.seek(to: 1.8)
        try await expectPage([.grey, .grey], in: preview)
        let photo = try folder.photo("a.png", color: .blue)
        _ = await reopened.importMedia(from: [photo], onto: .frame(reopened.project.frames[2].id))
        preview.show(reopened.project, scale: 0.5)
        try await expectPage([.grey, .grey, .blue], in: preview)

        preview.playback.seek(to: 0)
        preview.playback.play()
        try await wait("plays") { preview.playback.time > 0.6 }
        try await expectPage([.blue, .green, .blue], in: preview)
    }

    private var firstFrame: Frame.ID { editor.project.frames[0].id }

    /// Shows the page like the editor does.
    private func showTrimming() {
        preview.show(editor.project, scale: 0.5, trimming: editor.activeTrim)
    }

    @Test func draggingATrimPointShowsItsPictureWithoutANewPlayer() async throws {
        await add(try await clip([.red, .green, .blue, .grey]), to: 0)
        await add(try await clip([.green]), to: 1)
        try await expectPage([.red, .green])
        let player = playback.player

        editor.beginTrimming(.end, of: firstFrame)
        showTrimming()
        // The clip ends right before each point, so at 1.5 s it is still blue.
        for (time, color) in [(1.5, RGB.blue), (0.9, .green), (1.2, .blue), (1.0, .green)] {
            editor.trim(to: time)
            showTrimming()
            try await expectPage([color, .green])
        }
        editor.endTrimming()
        editor.beginTrimming(.start, of: firstFrame)
        showTrimming()
        editor.trim(to: 0.4)
        showTrimming()
        try await expectPage([.red, .green])
        #expect(playback.player === player)
        #expect(playback.duration == 2)

        editor.endTrimming()
        showTrimming()

        try await wait("plays the trimmed clip") { abs(playback.duration - 0.6) < 0.001 }
        try await expectPage([.red, .green])
        playback.seek(to: 0.3)
        try await expectPage([.green, .green])
    }

    @Test func theLastOfManyTrimStepsIsShown() async throws {
        await add(try await clip([.red, .green, .blue, .grey]), to: 0)
        try await expectPage([.red])

        editor.beginTrimming(.start, of: firstFrame)
        for step in 0...30 {
            editor.trim(to: Double(step) / 30 * 1.2)
            showTrimming()
        }

        try await expectPage([.blue])
    }

    @Test func playbackRestsWhileTrimmingAndGoesOnAfterwards() async throws {
        await add(try await clip([.red, .blue, .red, .blue]), to: 0)
        try await expectPage([.red])
        playback.play()
        try await wait("starts") { playback.time > 0.1 }

        editor.beginTrimming(.end, of: firstFrame)
        editor.trim(to: 1.6)
        showTrimming()
        try await wait("rests") { playback.player?.rate == 0 }
        #expect(playback.isPlaying)

        editor.endTrimming()
        showTrimming()
        try await wait("goes on") { playback.player?.rate == 1 && playback.time > 0.6 }
        #expect(abs(playback.duration - 1.6) < 0.001)
    }

    @Test func aHeldClipPlaysWithoutGaps() async throws {
        await add(try await clip([.red, .green], secondsPerPicture: 0.3), to: 0)
        editor.perform([.setEndBehavior(of: firstFrame, .holdLastFrame), .setDuration(1.5)])
        preview.show(editor.project, scale: 0.5)
        try await wait("ready") { playback.duration == 1.5 }
        try await expectPage([.red])
        let output = AVPlayerItemVideoOutput(pixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        ])
        let item = try #require(playback.player?.currentItem)
        item.add(output)

        playback.play()
        var pages = 0
        while playback.isPlaying {
            if let page = output.copyPixelBuffer(forItemTime: item.currentTime(), itemTimeForDisplay: nil) {
                let color = try Pixels(page)[540, 360]
                #expect(color.isClose(to: .red) || color.isClose(to: .green), "\(color) at \(playback.time)")
                pages += 1
            }
            try await Task.sleep(for: .milliseconds(5))
        }

        #expect(pages > 5)
        try await expectPage([.green])
        playback.seek(to: 1)
        try await expectPage([.green])
    }

    @Test func aStillPreviewFollowsTrimAndEndBehavior() async throws {
        _ = await editor.importMedia(from: [try await clip([.red, .green, .blue])], onto: .frame(firstFrame))
        editor.perform([.trimClip(in: firstFrame, .start, to: 0.6), .trimClip(in: firstFrame, .end, to: 1.4)])

        for (endBehavior, colors) in [(EndBehavior.loop, [RGB.green, .blue, .green]), (.holdLastFrame, [.green, .blue, .blue])] {
            editor.perform(.setEndBehavior(of: firstFrame, endBehavior))
            for (time, color) in zip([0.1, 0.6, 1], colors) {
                preview.show(editor.project, scale: 0.5, clipTime: time)
                try await wait("\(endBehavior) at \(time)") {
                    guard preview.showsAllMedia, let image = preview.image else { return false }
                    return try Pixels(image)[270, 180].isClose(to: color)
                }
            }
        }
    }

    /// Rebuilding the sound would hold up the player's clock for about 0.3 s, which is a gap.
    @Test func soundSettingsChangeWhilePlayingWithoutAGap() async throws {
        for (frame, frequency) in [440.0, 1_000].enumerated() {
            await add(try await folder.clip("\(frame).mov", TestClip(
                secondsPerPicture: 4, sound: TestSound(seconds: 4, frequency: frequency, level: 0.01))), to: frame)
        }
        let clips = editor.project.frames.prefix(2).map(\.id)
        try await wait("ready") { playback.duration == 4 && playback.player?.currentItem?.audioMix?.inputParameters.count == 2 }
        let player = try #require(playback.player)
        player.volume = 0
        playback.play()
        try await wait("starts") { player.currentTime().seconds > 0.3 }
        let start = (ContinuousClock.now, player.currentTime().seconds)

        for step in 0..<40 {
            editor.perform([.setMuted(clips[1], step.isMultiple(of: 2)), .setVolume(clips[0], Double(step) / 40)])
            preview.show(editor.project, scale: 0.5)
            try await Task.sleep(for: .milliseconds(30))
        }
        editor.perform([.setMuted(clips[1], false), .setVolume(clips[0], 0.5), .setVolume(clips[1], 0.25)])
        preview.show(editor.project, scale: 0.5)

        try await wait("the player has the new volumes") { volumes(of: player) == [0.25, 0.5] }
        #expect(playback.player === player)
        #expect(playback.isPlaying)
        let passed = (ContinuousClock.now - start.0) / .seconds(1)
        let played = player.currentTime().seconds - start.1
        #expect(abs(passed - played) < 0.1, "played \(played) s in \(passed) s")
    }

    private func volumes(of player: AVPlayer) -> [Float] {
        let parameters = player.currentItem?.audioMix?.inputParameters ?? []
        return parameters.map { parameters in
            var volume: Float = -1
            _ = parameters.getVolumeRamp(for: .zero, startVolume: &volume, endVolume: nil, timeRange: nil)
            return volume
        }.sorted()
    }
}
