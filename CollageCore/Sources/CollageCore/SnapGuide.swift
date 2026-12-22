import CoreGraphics

/// Something the dragged frames line up with, in page pixels.
public enum SnapGuide: Equatable, Sendable {
    case verticalLine(x: CGFloat)
    case horizontalLine(y: CGFloat)
    /// The standard gap between a dragged frame and its neighbor.
    case gap(CGRect)
}
