import Foundation

extension Project {
    public static let framesPerSecond = 30
    /// In seconds.
    public static let videoFrameLength: TimeInterval = 1 / Double(framesPerSecond)
    /// What the user can choose instead of the length of the longest clip.
    public static let durationOverrideRange: ClosedRange<TimeInterval> = 1...600
    private static let longestStory: TimeInterval = 60

    /// In seconds and whole video frames. 0 without clips.
    public var duration: TimeInterval {
        guard hasClips else { return 0 }
        return durationOverride ?? automaticDuration
    }

    /// The length of the longest trimmed clip in seconds, in whole video frames. 0 without clips.
    public var automaticDuration: TimeInterval {
        guard let longest = clips.values.map(\.trimmedDuration).max() else { return 0 }
        return max(longest.inWholeVideoFrames(.down), Self.videoFrameLength)
    }

    var frameCount: Int {
        Int((duration * Double(Self.framesPerSecond)).rounded())
    }

    /// Then Instagram may split it. The limit comes mainly from third-party
    /// sources and may change.
    public var isLongerThanOneStory: Bool { duration > Self.longestStory }

    mutating func setDuration(_ seconds: TimeInterval?) {
        let range = Self.durationOverrideRange
        durationOverride = seconds.map { min(max($0.inWholeVideoFrames(), range.lowerBound), range.upperBound) }
    }

    /// The override belongs to the clips. A clip that is added later must not get it.
    mutating func removeDurationOverrideWithoutClips() {
        if !hasClips { durationOverride = nil }
    }
}
