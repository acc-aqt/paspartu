import CoreGraphics
import Foundation

public struct Frame: Codable, Equatable, Identifiable, Sendable {
    public private(set) var id: UUID
    public internal(set) var rect: CGRect
    public internal(set) var crop = Crop()
    public internal(set) var media: Media?

    init(rect: CGRect) {
        id = UUID()
        self.rect = rect
    }

    func duplicate() -> Frame {
        var copy = self
        copy.id = UUID()
        copy.rect = rect.offsetBy(dx: 40, dy: 40)
        // The same sound twice would only be louder.
        copy.media?.clip?.isMuted = true
        return copy
    }
}

extension Project {
    public func frame(withID id: Frame.ID) -> Frame? {
        frames.first { $0.id == id }
    }
}

public struct Media: Codable, Equatable, Sendable {
    /// Name of the file in the project's `MediaStore`.
    public let file: String
    /// Size after the file's orientation is applied.
    public let pixelSize: CGSize
    /// Only for clips.
    public internal(set) var clip: Clip?
    /// Name of the original file without its extension. Projects saved before names were kept have none.
    public let name: String?
}
