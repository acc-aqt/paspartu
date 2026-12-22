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
        !clips.isEmpty
    }

    var clips: [Frame.ID: Clip] {
        frames.reduce(into: [:]) { $0[$1.id] = $1.media?.clip }
    }

    /// The length of the longest clip in seconds, in whole video frames. 0 without clips.
    public var duration: TimeInterval {
        Double(frameCount) / Double(Self.framesPerSecond)
    }

    var frameCount: Int {
        guard let longest = clips.values.map(\.duration).max() else { return 0 }
        // The small addition keeps a clip of exactly n frames at n frames.
        return max(Int((longest * Double(Self.framesPerSecond) + 0.001).rounded(.down)), 1)
    }

    /// Only the first clip added is audible. A replacement keeps the sound setting of the clip it replaces.
    func withStartingSound(_ media: Media, replacing old: Media?) -> Media {
        var media = media
        media.clip?.isMuted = old?.clip?.isMuted ?? hasClips
        return media
    }
}
