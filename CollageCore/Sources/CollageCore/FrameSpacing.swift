import CoreGraphics

public enum SpacingDirection: Sendable {
    case horizontally, vertically

    fileprivate var axis: PageAxis { self == .horizontally ? .x : .y }
}

extension Editor {
    /// With fewer than three frames there is nothing between the outer ones.
    public var canSpaceSelection: Bool { selection.count >= 3 }

    /// Makes the gaps between the selected frames equal, to within the 1 px that whole pixels need. The two outer
    /// frames stay. Frames that don't fit between them overlap, with equal distances between their centers.
    public func spaceSelection(_ direction: SpacingDirection) {
        endGestures()
        guard canSpaceSelection else { return }
        let axis = direction.axis
        let frames = selectedFrames.sorted {
            $0.rect.position(of: .center, along: axis) < $1.rect.position(of: .center, along: axis)
        }
        let starts = evenlySpacedStarts(of: frames.map(\.rect), along: axis)
        let inner = zip(frames, starts).dropFirst().dropLast()
        perform(.setFrameRects(Dictionary(uniqueKeysWithValues: inner.map { frame, start in
            (frame.id, frame.rect.moved(to: start.rounded(), along: axis))
        })))
    }

    private func evenlySpacedStarts(of rects: [CGRect], along axis: PageAxis) -> [CGFloat] {
        let first = rects[0], last = rects[rects.count - 1]
        let steps = CGFloat(rects.count - 1)
        let lengths = rects.map { $0.length(along: axis) }
        let firstStart = first.position(of: .start, along: axis)
        let gap = (last.position(of: .end, along: axis) - firstStart - lengths.reduce(0, +)) / steps

        if gap >= 0 {
            return rects.indices.map { firstStart + lengths[..<$0].reduce(0, +) + CGFloat($0) * gap }
        }
        let firstCenter = first.position(of: .center, along: axis)
        let step = (last.position(of: .center, along: axis) - firstCenter) / steps
        return rects.indices.map { firstCenter + CGFloat($0) * step - lengths[$0] / 2 }
    }
}
