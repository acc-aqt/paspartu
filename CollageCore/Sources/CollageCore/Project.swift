import CoreGraphics
import Foundation

/// Everything a saved collage remembers, except the media files themselves. Positions and sizes are in page pixels,
/// with the origin at the top left of the page.
public struct Project: Codable, Equatable, Sendable {
    /// Raise this when an older version of the app could not read the project correctly.
    public static let currentFormatVersion = 1

    public private(set) var formatVersion = currentFormatVersion
    public internal(set) var pageSize = CGSize(width: 1080, height: 1920)
    public internal(set) var background = PageColor.white
    public internal(set) var margin: CGFloat = 68
    public internal(set) var gap: CGFloat = 16
    public internal(set) var layout = Layout.stackOf3
    /// In seconds. Nil makes the project as long as its longest trimmed clip.
    public internal(set) var durationOverride: TimeInterval?
    /// In stacking order: the last frame is in front.
    public internal(set) var frames: [Frame]

    public init() {
        frames = layout.frameRects(pageSize: pageSize, margin: margin, gap: gap).map { Frame(rect: $0) }
    }
}

/// An sRGB color with components from 0 to 1.
public struct PageColor: Codable, Equatable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    public static let white = PageColor(red: 1, green: 1, blue: 1)
}
