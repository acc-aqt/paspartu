import AVFoundation
import CollageCore
import Testing

@MainActor @Suite struct PlaceClipTests {
    let folder: TestFolder
    let editor = Editor()

    init() throws {
        folder = try TestFolder()
    }

    private var clips: [Clip?] { editor.project.frames.map { $0.media?.clip } }

    @Test(arguments: [("a.mp4", AVVideoCodecType.h264), ("a.mp4", .hevc), ("a.mov", .h264), ("a.MOV", .hevc)])
    func clipsInTheSupportedFormatsFillAFrame(name: String, codec: AVVideoCodecType) async throws {
        let clip = try await folder.clip(name, TestClip(secondsPerPicture: 0.5, codec: codec))
        let frame = editor.project.frames[1]

        let failures = await editor.importMedia(from: [clip], onto: .frame(frame.id))

        #expect(failures.isEmpty)
        let media = try #require(editor.project.frames[1].media)
        #expect(editor.project.frames[1].rect == frame.rect)
        #expect(media.pixelSize == CGSize(width: 320, height: 180))
        #expect(abs(try #require(media.clip).duration - 0.5) < 0.05)
    }

    @Test(arguments: [0, 90, 180, 270])
    func theSizeOfAClipIsItsUprightSize(rotation: Int) async throws {
        let clip = try await folder.clip("a.mov", TestClip(
            secondsPerPicture: 0.1, size: CGSize(width: 180, height: 320), rotation: rotation))

        #expect(await editor.importMedia(from: [clip], onto: .page).isEmpty)

        #expect(editor.project.frames[0].media?.pixelSize == CGSize(width: 180, height: 320))
    }

    @Test func unsupportedAndDamagedClipsAreReportedAndChangeNothing() async throws {
        let before = editor.project
        let proRes = try await folder.clip("prores.mov", TestClip(secondsPerPicture: 0.1, codec: .proRes422))
        let damaged = try folder.file("damaged.mp4", containing: Data("not a clip".utf8))
        let whole = try await folder.clip("whole.mov", TestClip(secondsPerPicture: 0.1))
        let cutOff = try folder.file("cut-off.mov", containing: Data(contentsOf: whole).prefix(500))
        let other = try folder.file("film.avi", containing: Data("other".utf8))

        let failures = await editor.importMedia(from: [proRes, damaged, cutOff, other], onto: .page)

        #expect(failures.map { $0.error as? ImportError } == [
            .unsupportedCodec, .unreadableFile, .unreadableFile, .unsupportedFormat,
        ])
        #expect(editor.project == before)
    }

    @Test func theProjectLastsAsLongAsItsLongestClip() async throws {
        #expect(editor.project.duration == 0)
        let photo = try folder.photo("a.png")
        let short = try await folder.clip("short.mov", TestClip(secondsPerPicture: 0.4))
        let long = try await folder.clip("long.mov", TestClip(secondsPerPicture: 1))

        _ = await editor.importMedia(from: [photo, long, short], onto: .page)

        #expect(editor.project.duration == 1)
    }

    @Test func onlyTheFirstClipAddedIsAudible() async throws {
        let photo = try folder.photo("a.png")
        let clip = try await folder.clip("a.mov", TestClip(secondsPerPicture: 0.1))
        let frames = editor.project.frames.map(\.id)

        _ = await editor.importMedia(from: [clip], onto: .frame(frames[2]))
        _ = await editor.importMedia(from: [clip, clip], onto: .page)
        #expect(clips.map { $0?.isMuted } == [true, true, false])

        // A replacement keeps the sound setting of the clip it replaces.
        _ = await editor.importMedia(from: [clip], onto: .frame(frames[2]))
        _ = await editor.importMedia(from: [clip], onto: .frame(frames[0]))
        #expect(clips.map { $0?.isMuted } == [true, true, false])

        // Removing the audible clip doesn't turn on the sound of another one.
        _ = await editor.importMedia(from: [photo], onto: .frame(frames[2]))
        #expect(clips.map { $0?.isMuted } == [true, true, nil])

        // Without any clips, the next one is the first again.
        _ = await editor.importMedia(from: [photo, photo], onto: .frame(frames[0]))
        _ = await editor.importMedia(from: [photo], onto: .frame(frames[1]))
        _ = await editor.importMedia(from: [clip], onto: .frame(frames[1]))
        #expect(clips.map { $0?.isMuted } == [nil, false, nil])
    }
}
