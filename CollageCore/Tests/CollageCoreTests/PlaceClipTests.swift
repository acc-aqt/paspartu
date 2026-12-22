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

    @Test func onlyTheFirstClipWithSoundIsAudible() async throws {
        let photo = try folder.photo("a.png")
        let clip = try await folder.clip("a.mov", TestClip(secondsPerPicture: 0.1, sound: TestSound(seconds: 0.1)))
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
        editor.perform(.deleteFrames(Set(frames)))
        _ = await editor.importMedia(from: [clip], onto: .page)
        #expect(clips.map { $0?.isMuted } == [false])
    }

    @Test func aDuplicatedClipIsMuted() async throws {
        let clip = try await folder.clip("a.mov", TestClip(secondsPerPicture: 0.1))
        _ = await editor.importMedia(from: [clip], onto: .page)

        editor.perform(.duplicateFrames([editor.project.frames[0].id]))

        #expect(clips.compactMap { $0?.isMuted } == [false, true])
    }

    @Test func undoBringsARemovedClipBack() async throws {
        let clip = try await folder.clip("a.mov", TestClip(pictures: [.plain(.blue)], secondsPerPicture: 0.1))
        _ = await editor.importMedia(from: [clip], onto: .page)
        try FileManager.default.removeItem(at: clip)
        let before = editor.project
        editor.perform(.deleteFrames([editor.project.frames[0].id]))
        #expect(editor.project.duration == 0)

        editor.undo()

        #expect(editor.project == before)
        _ = try await editor.makeRendition()
    }

    @Test func savedClipsAreClonedAndKeepTheirSettings() async throws {
        let clip = try await folder.clip("a.mov", TestClip(
            pictures: [.plain(.blue)], secondsPerPicture: 0.2, sound: TestSound(seconds: 0.2)))
        _ = await editor.importMedia(from: [clip, clip], onto: .page)
        let package = folder.url.appending(path: "a.paspartu")

        try ProjectPackage.save(editor.project, mediaStore: editor.mediaStore, to: package)
        let opened = try ProjectPackage.open(package)

        #expect(opened.project == editor.project)
        #expect(opened.missingMediaCount == 0)
        #expect(opened.project.frames.map { $0.media?.clip?.isMuted } == [false, true])
        _ = try await Editor(project: opened.project, mediaStore: opened.mediaStore).makeRendition()
    }

    @Test func clipsHaveThumbnails() async throws {
        let clip = try await folder.clip("a.mov", TestClip(
            pictures: [.mixed], secondsPerPicture: 0.2, size: CGSize(width: 640, height: 360), rotation: 90))
        _ = await editor.importMedia(from: [clip], onto: .page)

        let media = try #require(editor.project.frames[0].media)
        let thumbnail = await MediaThumbnails(mediaStore: editor.mediaStore).thumbnail(of: media)

        let pixels = try Pixels(try #require(thumbnail))
        #expect((pixels.width, pixels.height) == (160, 90))
        #expect(pixels[40, 20].isClose(to: .red))
        #expect(pixels[120, 70].isClose(to: .grey))
    }

    @Test func thumbnailsOfHDRClipsHaveTheirColors() async throws {
        let clip = try await folder.clip("a.mov", TestClip(
            pictures: [.mixed], secondsPerPicture: 0.1, size: CGSize(width: 1920, height: 1080), codec: .hevc, isHLG: true))
        _ = await editor.importMedia(from: [clip], onto: .page)
        let media = try #require(editor.project.frames[0].media)

        let thumbnail = await MediaThumbnails(mediaStore: editor.mediaStore).thumbnail(of: media)

        let pixels = try Pixels(try #require(thumbnail))
        let (red, green, blue, grey) = (pixels[40, 20], pixels[120, 20], pixels[40, 70], pixels[120, 70])
        #expect(red.red > 150 && red.green < 60 && red.blue < 60, "\(red)")
        #expect(green.green > 100 && green.red < 60 && green.blue < 60, "\(green)")
        #expect(blue.blue > 150 && blue.red < 60 && blue.green < 60, "\(blue)")
        #expect(abs(grey.red - grey.green) < 4 && (90...130).contains(grey.red), "\(grey)")
    }
}
