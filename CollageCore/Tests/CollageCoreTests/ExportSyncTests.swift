import CollageCore
import Foundation
import Testing

/// Sound and picture of a clip change at the same moment. The export must keep that until its end.
@MainActor @Suite(.serialized) struct ExportSyncTests {
    let folder: TestFolder
    let editor = Editor()

    init() throws {
        folder = try TestFolder()
    }

    @Test func soundAndPictureAreInSync() async throws {
        try await checkSync(seconds: 3)
    }

    /// Takes about 30 s. Run it with `SLOW_TESTS=1`.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["SLOW_TESTS"] != nil))
    func soundAndPictureAreInSyncAfterAMinute() async throws {
        try await checkSync(seconds: 60)
    }

    /// Test clips have a variable frame rate, but every 0.075 s a frame starts exactly on time.
    private func checkSync(seconds: Double) async throws {
        let long = TestClip(
            pictures: Array(repeating: .plain(.red), count: Int(seconds / 1.5) - 1) + [.plain(.green)],
            secondsPerPicture: 1.5, sound: TestSound(start: seconds - 1.5, seconds: 1))
        // Not a whole number of video frames, so that every round starts at another point within a frame.
        let short = TestClip(
            pictures: [.plain(.red), .plain(.green)], secondsPerPicture: 0.525, sound: TestSound(start: 0.525, seconds: 0.3))

        try await check(heard: long, with: short, changeInRound: seconds - 1.5)
        try await check(heard: short, with: long, changeInRound: 0.525)
    }

    /// Only the first clip is heard.
    private func check(heard: TestClip, with other: TestClip, changeInRound change: Double) async throws {
        let editor = Editor()
        for clip in [heard, other] {
            let file = try await folder.clip("\(UUID().uuidString).mov", clip)
            #expect(await editor.importMedia(from: [file], onto: .page).isEmpty)
        }
        let round = try #require(editor.project.frames[0].media?.clip?.duration)
        let time = change + round * ((editor.project.duration - change - 0.05) / round).rounded(.down)
        let output = folder.url.appending(path: "\(UUID().uuidString).mp4")

        try await editor.exportVideo(to: output)

        let video = VideoFile(output)
        let heardAt = try await video.lastSoundStart()
        let seenAt = Double(try await video.lastStart(of: .green, x: 540, y: 360, inLast: 3)) / 30
        #expect(abs(heardAt - time) < 0.01, "heard at \(heardAt), expected at \(time)")
        // The change is seen in the first frame after it.
        #expect(seenAt > time - 0.001 && seenAt < time + 1.0 / 30, "seen at \(seenAt), expected at \(time)")
    }
}
