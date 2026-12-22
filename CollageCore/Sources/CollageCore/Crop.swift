import CoreGraphics

/// Which part of the media its frame shows.
public struct Crop: Codable, Equatable, Sendable {
    /// The point of the media at the center of the frame, from (0, 0) at the top left to (1, 1).
    public var focus = CGPoint(x: 0.5, y: 0.5)
    /// 1 is the smallest size that covers the frame.
    public var zoom: CGFloat = 1

    public init() {}

    /// Keeps everything that does not depend on the frame's shape.
    mutating func center() {
        focus = CGPoint(x: 0.5, y: 0.5)
        zoom = 1
    }

    /// Where the whole media lies when `frame` shows this crop of it. The media always covers the frame, even when
    /// the focus is too close to an edge. This is the only crop calculation: rendering, export and editing all use it.
    public func mediaRect(for mediaSize: CGSize, in frame: CGRect) -> CGRect {
        let scale = max(frame.width / mediaSize.width, frame.height / mediaSize.height) * max(zoom, 1)
        let size = CGSize(width: mediaSize.width * scale, height: mediaSize.height * scale)
        let x = frame.midX - focus.x * size.width
        let y = frame.midY - focus.y * size.height
        return CGRect(
            x: min(max(x, frame.maxX - size.width), frame.minX),
            y: min(max(y, frame.maxY - size.height), frame.minY),
            width: size.width, height: size.height)
    }
}
