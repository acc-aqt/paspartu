import CoreGraphics
import Foundation

public struct Frame: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public internal(set) var rect: CGRect
    public internal(set) var crop = Crop()
    public internal(set) var media: Media?

    init(rect: CGRect) {
        id = UUID()
        self.rect = rect
    }
}

public struct Media: Codable, Equatable, Sendable {
    /// Name of the file in the project's `MediaStore`.
    public let file: String
    /// Size after the file's orientation is applied.
    public let pixelSize: CGSize
    /// Only for clips.
    public internal(set) var clip: Clip?
}
