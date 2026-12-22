import CoreGraphics

/// How far media is turned clockwise inside its frame. The frame itself never turns.
public enum Rotation: Int, Codable, CaseIterable, Sendable {
    case none = 0
    case clockwise = 90
    case upsideDown = 180
    case counterclockwise = 270

    func turned(_ direction: RotationDirection) -> Rotation {
        let degrees = rawValue + (direction == .clockwise ? 90 : 270)
        return Rotation(rawValue: degrees % 360)!
    }

    var inverse: Rotation { Rotation(rawValue: (360 - rawValue) % 360)! }

    func size(of uprightSize: CGSize) -> CGSize {
        switch self {
        case .none, .upsideDown: uprightSize
        case .clockwise, .counterclockwise: CGSize(width: uprightSize.height, height: uprightSize.width)
        }
    }

    /// Where a point of the upright media ends up. Both run from (0, 0) at the top left to (1, 1).
    func position(of point: CGPoint) -> CGPoint {
        switch self {
        case .none: point
        case .clockwise: CGPoint(x: 1 - point.y, y: point.x)
        case .upsideDown: CGPoint(x: 1 - point.x, y: 1 - point.y)
        case .counterclockwise: CGPoint(x: point.y, y: 1 - point.x)
        }
    }
}

public enum RotationDirection: Sendable {
    case clockwise, counterclockwise
}
