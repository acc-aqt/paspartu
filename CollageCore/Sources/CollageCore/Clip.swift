import Foundation

/// What a project remembers about a video, besides its file and size.
public struct Clip: Codable, Equatable, Sendable {
    /// In seconds.
    public let duration: TimeInterval
    /// Whether the file has sound that can be played.
    public let hasSound: Bool
    public internal(set) var isMuted = false
    /// From 0 to 1, the level of the file. Loud clips together play more quietly: see `Project.gains`.
    public internal(set) var volume = 1.0

    init(duration: TimeInterval, hasSound: Bool) {
        self.duration = duration
        self.hasSound = hasSound
    }

    /// Projects saved before clips had sound settings don't have all of them.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        duration = try values.decode(TimeInterval.self, forKey: .duration)
        hasSound = try values.decodeIfPresent(Bool.self, forKey: .hasSound) ?? true
        isMuted = try values.decode(Bool.self, forKey: .isMuted)
        volume = try values.decodeIfPresent(Double.self, forKey: .volume) ?? 1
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

    /// Only the first clip added is audible. A replacement keeps the sound settings of the clip it replaces.
    func withStartingSound(_ media: Media, replacing old: Media?) -> Media {
        var media = media
        media.clip?.isMuted = old?.clip?.isMuted ?? hasClips
        media.clip?.volume = old?.clip?.volume ?? 1
        return media
    }
}
