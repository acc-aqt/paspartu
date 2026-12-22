import Foundation

/// The two points that decide which part of a clip plays.
public enum TrimEdge: Sendable {
    case start, end
}

extension Clip {
    /// Shorter parts would only flicker when they loop.
    public static let minimumTrimmedDuration: TimeInterval = 0.5

    public var trimmedDuration: TimeInterval { trimEnd - trimStart }
    public var canTrim: Bool { duration > Self.minimumTrimmedDuration }

    /// Points are in seconds from the beginning of the clip and move to the closest whole video frame. A clip that ends
    /// within a video frame keeps this last bit unless a whole frame is cut off.
    mutating func trim(_ edge: TrimEdge, to seconds: TimeInterval) {
        guard canTrim else { return }
        switch edge {
        case .start:
            let latest = (trimEnd - Self.minimumTrimmedDuration).inWholeVideoFrames(.down)
            trimStart = min(max(seconds.inWholeVideoFrames(), 0), latest)
        case .end:
            let earliest = trimStart + Self.minimumTrimmedDuration
            let end = max(seconds, earliest).inWholeVideoFrames()
            trimEnd = end < duration.inWholeVideoFrames(.down) ? end : duration
        }
    }
}

extension Media {
    var untrimmed: Media {
        var media = self
        if let clip {
            media.clip?.trimStart = 0
            media.clip?.trimEnd = clip.duration
        }
        return media
    }
}

extension TimeInterval {
    /// The small addition keeps a time of exactly n frames at n frames.
    func inWholeVideoFrames(_ rule: FloatingPointRoundingRule = .toNearestOrAwayFromZero) -> TimeInterval {
        let framesPerSecond = Double(Project.framesPerSecond)
        return (self * framesPerSecond + 0.001).rounded(rule) / framesPerSecond
    }
}

/// The trim point that is being dragged.
public struct ActiveTrim: Equatable, Sendable {
    public let frame: Frame.ID
    public let edge: TrimEdge

    public init(frame: Frame.ID, edge: TrimEdge) {
        self.frame = frame
        self.edge = edge
    }
}

extension Editor {
    /// Everything until `endTrimming` is one undo step. Ends crop mode, whose picture would hide the trim point's.
    public func beginTrimming(_ edge: TrimEdge, of frame: Frame.ID) {
        endGestures()
        endCropping()
        activeTrim = ActiveTrim(frame: frame, edge: edge)
        beginStep()
    }

    /// In seconds from the beginning of the clip. Does nothing after an undo ended the drag.
    public func trim(to seconds: TimeInterval) {
        guard let activeTrim else { return }
        perform(.trimClip(in: activeTrim.frame, activeTrim.edge, to: seconds))
    }

    public func endTrimming() {
        guard activeTrim != nil else { return }
        activeTrim = nil
        endStep()
    }
}
