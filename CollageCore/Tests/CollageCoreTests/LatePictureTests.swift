import CollageCore
import Foundation
import Testing

/// Clips cut without re-encoding can have sound that starts before the first picture.
@MainActor @Suite(.serialized) struct LatePictureTests {
    let folder: TestFolder
    let editor = Editor()

    init() throws {
        folder = try TestFolder()
    }

    /// Picture and sound change together half a second after the first picture.
    @Test(arguments: ["a.mov", "a.mp4"])
    func aClipBeginsAtItsFirstPictureAndStaysInSync(name: String) async throws {
        let file = try await folder.clip(name, TestClip(
            pictures: [.plain(.red), .plain(.green)], secondsPerPicture: 0.5, pictureStart: 0.4,
            sound: TestSound(start: 0.9, seconds: 0.5)))
        let long = try await folder.clip("long.mov", TestClip(pictures: [.plain(.blue)], secondsPerPicture: 2))

        #expect(await editor.importMedia(from: [file, long], onto: .page).isEmpty)

        #expect(editor.project.frames[0].media?.clip?.duration == 1)
        let output = folder.url.appending(path: "out.mp4")
        try await editor.exportVideo(to: output)
        let video = VideoFile(output)
        for time in [0, 0.4, 1, 1.4] { #expect(try await video.page(at: time)[540, 360].isClose(to: .red), "\(time)") }
        for time in [0.6, 0.9, 1.6, 1.9] { #expect(try await video.page(at: time)[540, 360].isClose(to: .green), "\(time)") }
        #expect(abs(try await video.lastSoundStart() - 1.5) < 0.01)
    }

    /// Encoders that reorder frames start a few frames late. An edit list normally hides that, but some files have none.
    @Test func aClipWithoutAnEditListExports() async throws {
        let file = try await folder.clip("a.mp4", TestClip(secondsPerPicture: 1))
        var data = try Data(contentsOf: file)
        data.replaceSubrange(try #require(data.range(of: Data("edts".utf8))), with: Data("free".utf8))
        try data.write(to: file)

        #expect(await editor.importMedia(from: [file], onto: .page).isEmpty)

        #expect(try #require(editor.project.frames[0].media?.clip).duration < 0.95)
        let output = folder.url.appending(path: "out.mp4")
        try await editor.exportVideo(to: output)
        #expect(try await VideoFile(output).colors(x: 540, y: 360).allSatisfy { $0.isClose(to: .red) })
    }
}
