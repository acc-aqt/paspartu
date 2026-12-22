import Foundation

/// What a project remembers about a video, besides its file and size. Times are in seconds.
public struct Clip: Codable, Equatable, Sendable {
    public let duration: TimeInterval
    public internal(set) var isMuted = false
    /// The part that plays, measured from the beginning of the clip.
    public internal(set) var trimStart: TimeInterval = 0
    public internal(set) var trimEnd: TimeInterval
    public internal(set) var endBehavior = EndBehavior.loop

    init(duration: TimeInterval) {
        self.duration = duration
        trimEnd = duration
    }

    /// Settings that are newer than the project get their defaults.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(duration: try values.decode(TimeInterval.self, forKey: .duration))
        isMuted = try values.decodeIfPresent(Bool.self, forKey: .isMuted) ?? isMuted
        trimStart = try values.decodeIfPresent(TimeInterval.self, forKey: .trimStart) ?? trimStart
        trimEnd = try values.decodeIfPresent(TimeInterval.self, forKey: .trimEnd) ?? trimEnd
        endBehavior = try values.decodeIfPresent(EndBehavior.self, forKey: .endBehavior) ?? endBehavior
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

    /// Only the first clip added is audible. A replacement keeps the sound setting and the end behavior of the clip it
    /// replaces, but not its trim, which says nothing about another clip.
    func withStartingSettings(_ media: Media, replacing old: Media?) -> Media {
        var media = media
        media.clip?.isMuted = old?.clip?.isMuted ?? hasClips
        media.clip?.endBehavior = old?.clip?.endBehavior ?? .loop
        return media
    }
}
