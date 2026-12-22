/// How frames move in the stacking order.
public enum StackingMove: Sendable {
    /// Past the next frame in front.
    case forward
    /// Past the next frame behind.
    case backward
    case toFront
    case toBack

    func applied(to frames: [Frame], moving ids: Set<Frame.ID>) -> [Frame] {
        switch self {
        case .forward: Self.oneStepTowardsEnd(frames, moving: ids)
        case .backward: Self.oneStepTowardsEnd(frames.reversed(), moving: ids).reversed()
        case .toFront: frames.filter { !ids.contains($0.id) } + frames.filter { ids.contains($0.id) }
        case .toBack: frames.filter { ids.contains($0.id) } + frames.filter { !ids.contains($0.id) }
        }
    }

    /// Moving frames never pass each other, so the ones already at the end stay there.
    private static func oneStepTowardsEnd(_ frames: [Frame], moving ids: Set<Frame.ID>) -> [Frame] {
        var frames = frames
        for index in frames.indices.dropLast().reversed()
        where ids.contains(frames[index].id) && !ids.contains(frames[index + 1].id) {
            frames.swapAt(index, index + 1)
        }
        return frames
    }
}
