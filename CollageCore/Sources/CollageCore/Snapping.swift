import CoreGraphics

enum PageAxis: CaseIterable {
    case x, y

    var other: PageAxis { self == .x ? .y : .x }
}

/// The lines of a rectangle that can snap: its two edges and its center.
enum SnapAnchor: CaseIterable {
    case start, center, end
}

/// Finds what a dragged rectangle lines up with. Other frames never include the dragged ones.
struct Snapping {
    private struct Target {
        let position: CGFloat
        let anchors: Set<SnapAnchor>
        let guide: SnapGuide
    }

    let distance: CGFloat
    private let page: CGRect
    private let margin: CGFloat
    private let gap: CGFloat
    private let others: [CGRect]

    /// Positions closer than this are the same. Scaling a frame leaves tiny rounding errors.
    private static let tolerance: CGFloat = 0.01

    init(project: Project, dragged: Set<Frame.ID>, distance: CGFloat) {
        self.distance = distance
        let page = CGRect(origin: .zero, size: project.pageSize)
        self.page = page
        margin = project.margin
        gap = project.gap
        others = project.frames.filter { !dragged.contains($0.id) && $0.rect.intersects(page) }.map(\.rect)
    }

    /// How far to move the rectangle's anchors to the nearest target, if one is within the snap distance.
    func shift(of rect: CGRect, anchors: [SnapAnchor], along axis: PageAxis) -> CGFloat? {
        var nearest: CGFloat?
        // A neighbor must stay one when the other axis snaps too, so it has to overlap by more than that can change.
        for target in targets(for: rect, along: axis, minimumOverlap: distance) {
            for anchor in anchors where target.anchors.contains(anchor) {
                let shift = target.position - rect.position(of: anchor, along: axis)
                // Of equally near targets the first one always wins, so that a frame does not jump between them.
                if abs(shift) <= distance, abs(shift) < abs(nearest ?? .infinity) { nearest = shift }
            }
        }
        return nearest
    }

    /// Everything the rectangle's anchors line up with at its final position.
    func guides(for rect: CGRect, anchors: [SnapAnchor], along axis: PageAxis) -> [SnapGuide] {
        var guides: [SnapGuide] = []
        for target in targets(for: rect, along: axis, minimumOverlap: Self.tolerance) {
            let isMet = anchors.contains {
                target.anchors.contains($0)
                    && abs(target.position - rect.position(of: $0, along: axis)) < Self.tolerance
            }
            if isMet, !guides.contains(target.guide) { guides.append(target.guide) }
        }
        return guides
    }

    /// Always in the same order: the margin, the page center, then the other frames from back to front.
    private func targets(for rect: CGRect, along axis: PageAxis, minimumOverlap: CGFloat) -> [Target] {
        let marginStart = page.position(of: .start, along: axis) + margin
        let marginEnd = page.position(of: .end, along: axis) - margin
        return [
            Target(position: marginStart, anchors: [.start], guide: axis.line(at: marginStart)),
            Target(position: marginEnd, anchors: [.end], guide: axis.line(at: marginEnd)),
            centerTarget(of: page, along: axis),
        ] + others.flatMap { other in
            edgeTargets(of: other, along: axis) + [centerTarget(of: other, along: axis)]
                + gapTargets(for: rect, nextTo: other, along: axis, minimumOverlap: minimumOverlap)
        }
    }

    private func centerTarget(of rect: CGRect, along axis: PageAxis) -> Target {
        let position = rect.position(of: .center, along: axis)
        return Target(position: position, anchors: [.start, .center, .end], guide: axis.line(at: position))
    }

    private func edgeTargets(of rect: CGRect, along axis: PageAxis) -> [Target] {
        [SnapAnchor.start, .end].map { edge in
            let position = rect.position(of: edge, along: axis)
            return Target(position: position, anchors: [.start, .end], guide: axis.line(at: position))
        }
    }

    /// Only frames beside each other have a gap between them.
    private func gapTargets(
        for rect: CGRect, nextTo other: CGRect, along axis: PageAxis, minimumOverlap: CGFloat
    ) -> [Target] {
        guard let overlap = rect.overlap(with: other, along: axis.other), overlap.length > minimumOverlap else {
            return []
        }

        let after = other.position(of: .end, along: axis)
        let before = other.position(of: .start, along: axis) - gap
        let gapAfter = axis.rect(from: after, length: gap, across: overlap)
        let gapBefore = axis.rect(from: before, length: gap, across: overlap)
        return [
            Target(position: after + gap, anchors: [.start], guide: .gap(gapAfter)),
            Target(position: before, anchors: [.end], guide: .gap(gapBefore)),
        ]
    }
}

extension CGRect {
    func position(of anchor: SnapAnchor, along axis: PageAxis) -> CGFloat {
        switch (anchor, axis) {
        case (.start, .x): minX
        case (.center, .x): midX
        case (.end, .x): maxX
        case (.start, .y): minY
        case (.center, .y): midY
        case (.end, .y): maxY
        }
    }

    func length(along axis: PageAxis) -> CGFloat {
        axis == .x ? width : height
    }

    /// The part of an axis that both cover.
    func overlap(with other: CGRect, along axis: PageAxis) -> ClosedRange<CGFloat>? {
        let start = max(position(of: .start, along: axis), other.position(of: .start, along: axis))
        let end = min(position(of: .end, along: axis), other.position(of: .end, along: axis))
        return start <= end ? start...end : nil
    }

    /// The same size, with its left or top edge somewhere else.
    func moved(to start: CGFloat, along axis: PageAxis) -> CGRect {
        switch axis {
        case .x: CGRect(x: start, y: minY, width: width, height: height)
        case .y: CGRect(x: minX, y: start, width: width, height: height)
        }
    }
}

extension ClosedRange<CGFloat> {
    var length: CGFloat { upperBound - lowerBound }
}

private extension PageAxis {
    func line(at position: CGFloat) -> SnapGuide {
        switch self {
        case .x: .verticalLine(x: position)
        case .y: .horizontalLine(y: position)
        }
    }

    func rect(from start: CGFloat, length: CGFloat, across range: ClosedRange<CGFloat>) -> CGRect {
        switch self {
        case .x: CGRect(x: start, y: range.lowerBound, width: length, height: range.length)
        case .y: CGRect(x: range.lowerBound, y: start, width: range.length, height: length)
        }
    }
}
