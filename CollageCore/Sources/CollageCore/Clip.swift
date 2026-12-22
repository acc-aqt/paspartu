import Foundation

/// What a project remembers about a video, besides its file and size.
public struct Clip: Codable, Equatable, Sendable {
    /// In seconds.
    public let duration: TimeInterval
    public internal(set) var isMuted = false

    init(duration: TimeInterval) {
        self.duration = duration
    }
}

extension Project {
    public static let framesPerSecond = 30

    public var hasClips: Bool {
        frames.contains { $0.media?.clip != nil }
    }

    /// The length of the longest clip in seconds, in whole video frames. 0 without clips.
    public var duration: TimeInterval {
        Double(frameCount) / Double(Self.framesPerSecond)
    }

    var frameCount: Int {
        guard let longest = frames.compactMap({ $0.media?.clip?.duration }).max() else { return 0 }
        // The small addition keeps a clip of exactly n frames at n frames.
        return max(Int((longest * Double(Self.framesPerSecond) + 0.001).rounded(.down)), 1)
    }

    /// Only the first clip added is audible. A replacement keeps the sound setting of the clip it replaces.
    func startsMuted(clipIn frame: Frame) -> Bool {
        frame.media?.clip?.isMuted ?? hasClips
    }
}
