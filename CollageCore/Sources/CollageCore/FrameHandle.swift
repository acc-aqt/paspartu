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
        let scale = max(1 + growth, Self.shortestSide / min(width, height))
        let size = CGSize(width: width * scale, height: height * scale)
        return CGRect(
            x: minX + fixed.x * (width - size.width), y: minY + fixed.y * (height - size.height),
            width: size.width, height: size.height)
    }
}
