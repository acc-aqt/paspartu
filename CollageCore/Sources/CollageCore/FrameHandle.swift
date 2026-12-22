import CoreGraphics

/// The points of a selected frame that resize it.
public enum FrameHandle: CaseIterable, Sendable {
    case topLeft, top, topRight, right, bottomRight, bottom, bottomLeft, left

    /// Where the handle sits on its frame, from (0, 0) at the top left to (1, 1).
    public var position: CGPoint {
        switch self {
        case .topLeft: CGPoint(x: 0, y: 0)
        case .top: CGPoint(x: 0.5, y: 0)
        case .topRight: CGPoint(x: 1, y: 0)
        case .right: CGPoint(x: 1, y: 0.5)
        case .bottomRight: CGPoint(x: 1, y: 1)
        case .bottom: CGPoint(x: 0.5, y: 1)
        case .bottomLeft: CGPoint(x: 0, y: 1)
        case .left: CGPoint(x: 0, y: 0.5)
        }
    }

    /// The edge this handle moves along an axis, if any.
    func anchors(along axis: PageAxis) -> [SnapAnchor] {
        switch axis == .x ? position.x : position.y {
        case 0: [.start]
        case 1: [.end]
        default: []
        }
    }
}

extension CGRect {
    /// In page pixels. Small enough for any collage, and large enough to still grab the frame.
    private static let shortestSide: CGFloat = 60

    /// The rectangle after dragging a handle. A corner keeps the shape and the opposite corner, an edge changes one
    /// dimension and keeps the opposite edge.
    func resized(by handle: FrameHandle, translation: CGSize) -> CGRect {
        switch handle {
        case .left: movingLeftEdge(to: (minX + translation.width).rounded())
        case .right: movingRightEdge(to: (maxX + translation.width).rounded())
        case .top: movingTopEdge(to: (minY + translation.height).rounded())
        case .bottom: movingBottomEdge(to: (maxY + translation.height).rounded())
        case .topLeft, .topRight, .bottomLeft, .bottomRight: scaled(by: handle, translation: translation)
        }
    }

    /// The rectangle after the edge or corner that a handle moves has snapped.
    func snapped(by handle: FrameHandle, to snapping: Snapping) -> CGRect {
        let horizontal = snapping.shift(of: self, anchors: handle.anchors(along: .x), along: .x)
        let vertical = snapping.shift(of: self, anchors: handle.anchors(along: .y), along: .y)
        return switch handle {
        case .left: movingLeftEdge(to: minX + (horizontal ?? 0))
        case .right: movingRightEdge(to: maxX + (horizontal ?? 0))
        case .top: movingTopEdge(to: minY + (vertical ?? 0))
        case .bottom: movingBottomEdge(to: maxY + (vertical ?? 0))
        case .topLeft, .topRight, .bottomLeft, .bottomRight:
            cornerSnapped(by: handle, horizontal: horizontal, vertical: vertical, within: snapping.distance)
        }
    }

    /// Both edges at a corner move together, so only the axis that needs less scaling snaps.
    private func cornerSnapped(
        by corner: FrameHandle, horizontal: CGFloat?, vertical: CGFloat?, within distance: CGFloat
    ) -> CGRect {
        let growths = [
            horizontal.map { $0 * (2 * corner.position.x - 1) / width },
            vertical.map { $0 * (2 * corner.position.y - 1) / height },
        ].compactMap { $0 }
        // The other edge must not jump further than the snap distance either.
        let reachable = growths.filter { abs($0) * max(width, height) <= distance }
        return scaled(by: corner, to: 1 + (reachable.min { abs($0) < abs($1) } ?? 0))
    }

    private func movingLeftEdge(to x: CGFloat) -> CGRect {
        let left = min(x, maxX - Self.shortestSide)
        return CGRect(x: left, y: minY, width: maxX - left, height: height)
    }

    private func movingRightEdge(to x: CGFloat) -> CGRect {
        CGRect(x: minX, y: minY, width: max(x - minX, Self.shortestSide), height: height)
    }

    private func movingTopEdge(to y: CGFloat) -> CGRect {
        let top = min(y, maxY - Self.shortestSide)
        return CGRect(x: minX, y: top, width: width, height: maxY - top)
    }

    private func movingBottomEdge(to y: CGFloat) -> CGRect {
        CGRect(x: minX, y: minY, width: width, height: max(y - minY, Self.shortestSide))
    }

    private func scaled(by corner: FrameHandle, translation: CGSize) -> CGRect {
        let fixed = CGPoint(x: 1 - corner.position.x, y: 1 - corner.position.y)
        let diagonal = CGVector(
            dx: (corner.position.x - fixed.x) * width, dy: (corner.position.y - fixed.y) * height)
        // The point on the diagonal that is closest to the pointer.
        let growth = (translation.width * diagonal.dx + translation.height * diagonal.dy)
            / (diagonal.dx * diagonal.dx + diagonal.dy * diagonal.dy)
        return scaled(by: corner, to: 1 + growth)
    }

    private func scaled(by corner: FrameHandle, to requestedScale: CGFloat) -> CGRect {
        let fixed = CGPoint(x: 1 - corner.position.x, y: 1 - corner.position.y)
        let scale = max(requestedScale, Self.shortestSide / min(width, height))
        let size = CGSize(width: width * scale, height: height * scale)
        return CGRect(
            x: minX + fixed.x * (width - size.width), y: minY + fixed.y * (height - size.height),
            width: size.width, height: size.height)
    }
}
