import Foundation

/// What a project remembers about a video, besides its file and size. Times are in seconds.
public struct Clip: Codable, Equatable, Sendable {
    public let duration: TimeInterval
    /// Whether the file has sound that can be played.
    public let hasSound: Bool
    public internal(set) var isMuted = false
    /// From 0 to 1, the level of the file. Loud clips together play more quietly: see `Project.gains`.
    public internal(set) var volume = 1.0
    /// The part that plays, measured from the beginning of the clip.
    public internal(set) var trimStart: TimeInterval = 0
    public internal(set) var trimEnd: TimeInterval
    public internal(set) var endBehavior = EndBehavior.loop

    init(duration: TimeInterval, hasSound: Bool) {
        self.duration = duration
        self.hasSound = hasSound
        trimEnd = duration
    }

    /// Projects saved before clips had all of these settings get their defaults.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        duration = try values.decode(TimeInterval.self, forKey: .duration)
        hasSound = try values.decodeIfPresent(Bool.self, forKey: .hasSound) ?? true
        isMuted = try values.decode(Bool.self, forKey: .isMuted)
        volume = try values.decodeIfPresent(Double.self, forKey: .volume) ?? 1
        trimStart = try values.decodeIfPresent(TimeInterval.self, forKey: .trimStart) ?? 0
        trimEnd = try values.decodeIfPresent(TimeInterval.self, forKey: .trimEnd) ?? duration
        endBehavior = try values.decodeIfPresent(EndBehavior.self, forKey: .endBehavior) ?? .loop
    }
}

/// What a clip does when it is shorter than the project.
public enum EndBehavior: String, Codable, CaseIterable, Sendable {
    case loop, holdLastFrame
}

extension Project {
    public var hasClips: Bool {
        !clips.isEmpty
    }

    var clips: [Frame.ID: Clip] {
        frames.reduce(into: [:]) { $0[$1.id] = $1.media?.clip }
    }

    /// A new clip is muted if there already is one with sound. A replacement keeps the sound settings and the end
    /// behavior of the clip it replaces, but not its trim, which says nothing about another clip.
    func withStartingSettings(_ media: Media, replacing old: Media?) -> Media {
        var media = media
        media.clip?.isMuted = old?.clip?.isMuted ?? clips.values.contains(where: \.hasSound)
        media.clip?.volume = old?.clip?.volume ?? 1
        media.clip?.endBehavior = old?.clip?.endBehavior ?? .loop
        return media
    }
}
