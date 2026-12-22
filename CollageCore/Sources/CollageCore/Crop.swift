import CoreGraphics

/// Which part of the media its frame shows.
public struct Crop: Codable, Equatable, Sendable {
    /// The point of the media at the center of the frame, from (0, 0) at the top left to (1, 1). It is a point of the
    /// upright media, before `rotation`, so rotating leaves it as it is and keeps the same part centered.
    public var focus = CGPoint(x: 0.5, y: 0.5)
    /// 1 is the smallest size that covers the frame.
    public var zoom: CGFloat = 1
    public var rotation = Rotation.none

    public init() {}

    /// Where the whole media, already rotated, lies when `frame` shows this crop of it. `mediaSize` is the size before
    /// rotation, and the origin is at the top left. The media always covers the frame, even when the focus is too close
    /// to an edge. This is the only crop calculation: rendering, export and editing all use it.
    public func mediaRect(for mediaSize: CGSize, in frame: CGRect) -> CGRect {
        let rotatedSize = rotation.size(of: mediaSize)
        let center = rotation.position(of: focus)
        let scale = max(frame.width / rotatedSize.width, frame.height / rotatedSize.height) * max(zoom, 1)
        let size = CGSize(width: rotatedSize.width * scale, height: rotatedSize.height * scale)
        let x = frame.midX - center.x * size.width
        let y = frame.midY - center.y * size.height
        return CGRect(
            x: min(max(x, frame.maxX - size.width), frame.minX),
            y: min(max(y, frame.maxY - size.height), frame.minY),
            width: size.width, height: size.height)
    }
}
