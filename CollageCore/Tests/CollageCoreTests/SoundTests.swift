import AVFoundation
import CollageCore
import Testing

/// Each clip has a tone of its own, so that the exported file tells which clips are heard and how loudly.
@MainActor @Suite(.serialized) struct SoundTests {
    let folder: TestFolder
    let editor = Editor()

    init() throws {
        folder = try TestFolder()
    }

    /// Adds a clip that plays a tone, or a silent one.
    @discardableResult
    private func addClip(tone frequency: Double?, level: Double = 1, channels: AVAudioChannelCount = 2) async throws -> Frame.ID {
        let known = Set(editor.project.frames.filter { $0.media != nil }.map(\.id))
        let file = try await folder.clip("\(UUID().uuidString).mov", TestClip(secondsPerPicture: 1, sound: frequency.map {
            TestSound(seconds: 1, channels: channels, frequency: $0, level: level)
        }))
        #expect(await editor.importMedia(from: [file], onto: .page).isEmpty)
        return try #require(editor.project.frames.first { $0.media != nil && !known.contains($0.id) }).id
    }

    private func exportedTones() async throws -> Tones {
        let output = folder.url.appending(path: "\(UUID().uuidString).mp4")
        try await editor.exportVideo(to: output)
        return Tones(try await VideoFile(output).sound(), from: 0.2, to: 0.8)
    }

    @Test func mutingDecidesWhichClipsAreHeard() async throws {
        let first = try await addClip(tone: 440, level: 0.25)
        let second = try await addClip(tone: 1_000, level: 0.25)

        editor.perform([.setMuted(first, true), .setMuted(second, false)])

        let tones = try await exportedTones()
        #expect(tones.level(of: 440) < 0.001)
        #expect(abs(tones.level(of: 1_000) - 0.25) < 0.01)
    }

    @Test(arguments: [AVAudioChannelCount(1), 2]) func aSingleClipAtFullVolumeKeepsItsLevel(channels: AVAudioChannelCount) async throws {
        try await addClip(tone: 440, channels: channels)
        try await addClip(tone: 1_000)

        let tones = try await exportedTones()

        #expect(abs(tones.level(of: 440) - 1) < 0.01)
        #expect(tones.distortion(besides: [440]) < 0.02)
    }

    @Test func severalLoudClipsAreMixedWithoutDistortion() async throws {
        let frequencies = [440.0, 1_000, 1_750]
        for frequency in frequencies {
            let clip = try await addClip(tone: frequency)
            editor.perform(.setMuted(clip, false))
        }

        let tones = try await exportedTones()

        for frequency in frequencies { #expect(abs(tones.level(of: frequency) - 1.0 / 3) < 0.01) }
        #expect(tones.distortion(besides: frequencies) < 0.02)
    }

    /// The worst case: all peaks fall together.
    @Test func loudClipsWithTheSameSoundAreMixedWithoutDistortion() async throws {
        for _ in 0..<4 {
            let clip = try await addClip(tone: 440)
            editor.perform(.setMuted(clip, false))
        }

        let tones = try await exportedTones()

        #expect(abs(tones.level(of: 440) - 1) < 0.01)
        #expect(tones.distortion(besides: [440]) < 0.02)
    }

    @Test func volumeSetsHowLoudAClipIs() async throws {
        let first = try await addClip(tone: 440)
        let second = try await addClip(tone: 1_000)
        editor.perform([.setVolume(first, 0.5), .setMuted(second, false), .setVolume(second, 0.25)])

        let quiet = try await exportedTones()
        // Quiet enough together, so nothing is lowered further.
        #expect(abs(quiet.level(of: 440) - 0.5) < 0.01)
        #expect(abs(quiet.level(of: 1_000) - 0.25) < 0.01)

        editor.perform(.setVolume(second, 1))
        let loud = try await exportedTones()
        // Too loud together: both are lowered, and one stays twice as loud as the other.
        #expect(abs(loud.level(of: 440) - 1.0 / 3) < 0.01)
        #expect(abs(loud.level(of: 1_000) - 2.0 / 3) < 0.01)
        #expect(loud.distortion(besides: [440, 1_000]) < 0.02)
    }

    @Test func aVolumeDragIsOneUndoStep() async throws {
        let clip = try await addClip(tone: 440)
        let before = editor.project

        let step = editor.beginStep()
        for percent in stride(from: 100, through: -10, by: -7) { editor.perform(.setVolume(clip, Double(percent) / 100), in: step) }
        editor.perform(.setVolume(clip, 0.301), in: step)
        editor.endStep(step)

        #expect(editor.project.frames[0].media?.clip?.volume == 0.3)
        editor.undo()
        #expect(editor.project == before)
        editor.redo()
        #expect(editor.project.frames[0].media?.clip?.volume == 0.3)
        editor.perform(.setVolume(clip, 7))
        #expect(editor.project.frames[0].media?.clip?.volume == 1)
    }

    @Test func aClipKnowsWhetherItCanBeHeard() async throws {
        let silent = try await addClip(tone: nil)
        let audible = try await addClip(tone: 440)
        editor.perform(.setMuted(audible, true))
        func clip(_ id: Frame.ID) -> Clip? { editor.project.frames.first { $0.id == id }?.media?.clip }

        #expect(clip(silent)?.hasSound == false)
        #expect(clip(silent)?.isAudible == false)
        #expect(clip(audible)?.hasSound == true)
        #expect(clip(audible)?.isAudible == false)

        editor.perform(.setMuted(audible, false))
        #expect(clip(audible)?.isAudible == true)

        editor.perform(.setVolume(audible, 0))
        #expect(clip(audible)?.isAudible == false)
    }

    @Test func theFirstClipWithSoundIsHeard() async throws {
        try await addClip(tone: nil)
        try await addClip(tone: 440)
        try await addClip(tone: 1_000)

        #expect(editor.project.frames.map { $0.media?.clip?.isAudible } == [false, true, false])
    }

    /// Only sound that is really there makes the others quieter.
    @Test func aClipWithoutSoundDoesNotLowerTheOthers() async throws {
        try await addClip(tone: nil)
        try await addClip(tone: 440)

        #expect(abs(try await exportedTones().level(of: 440) - 1) < 0.01)
    }

    @Test func aReplacementKeepsTheVolume() async throws {
        let clip = try await addClip(tone: 440)
        editor.perform([.setVolume(clip, 0.4), .setMuted(clip, true)])
        let file = try await folder.clip("b.mov", TestClip(secondsPerPicture: 0.1))

        #expect(await editor.importMedia(from: [file], onto: .frame(clip)).isEmpty)

        #expect(editor.project.frames[0].media?.clip?.volume == 0.4)
        #expect(editor.project.frames[0].media?.clip?.isMuted == true)
    }

    /// Some players and services expect every video to have sound.
    @Test(arguments: [true, false]) func aSilentPageExportsWithASilentTrack(clipsHaveSound: Bool) async throws {
        let clip = try await addClip(tone: clipsHaveSound ? 440 : nil)
        try await addClip(tone: clipsHaveSound ? 1_000 : nil)
        editor.perform(.setMuted(clip, true))
        let output = folder.url.appending(path: "out.mp4")

        try await editor.exportVideo(to: output)

        let video = VideoFile(output)
        let properties = try await video.properties()
        #expect(properties.audioCodecs == ["'aac '"])
        #expect(properties.seconds == 1)
        #expect(try await video.frameTimes().count == 30)
        let sound = try await video.sound()
        #expect(abs(sound.count - 48_000) < 2_048, "\(sound.count)")
        #expect(sound.allSatisfy { abs($0) < 0.0001 })
    }

    @Test func thePreviewSoundsLikeTheExport() async throws {
        let first = try await addClip(tone: 440)
        let second = try await addClip(tone: 1_000)
        let third = try await addClip(tone: 1_750)
        editor.perform([.setMuted(second, false), .setVolume(second, 0.5), .setVolume(first, 0.8), .setVolume(third, 0.9)])

        let exported = try await exportedTones()
        let preview = Tones(try await editor.makeRendition(for: .preview).sound(), from: 0.2, to: 0.8)

        for frequency in [440.0, 1_000, 1_750] {
            #expect(abs(preview.level(of: frequency) - exported.level(of: frequency)) < 0.005, "\(frequency)")
        }
    }
}
