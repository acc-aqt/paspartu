extension Clip {
    /// False if it is muted, turned down completely or has no sound.
    public var isAudible: Bool { hasSound && level > 0 }

    /// How loud the user wants it.
    var level: Float { isMuted ? 0 : Float(volume) }
}

extension Project {
    /// How loudly to play the sound of these frames. Loud clips could add up to more than a file can hold, which would
    /// distort them. So once their levels exceed 1 together, all are lowered by the same factor.
    func gains(of ids: Set<Frame.ID>) -> [Frame.ID: Float] {
        let levels = clips.filter { ids.contains($0.key) }.mapValues(\.level)
        let total = max(levels.values.reduce(0, +), 1)
        return levels.mapValues { $0 / total }
    }
}
