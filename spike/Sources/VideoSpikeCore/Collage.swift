import AVFoundation
import CoreImage

public struct CollageFrame {
    public enum Media {
        case clip(URL)
        case photo(URL)
    }

    /// Page pixels, with the origin at the top left.
    public var rect: CGRect
    public var media: Media
}

public enum HDRConversion: String, Sendable {
    /// AVFoundation hands the renderer frames that are already BT.709 SDR.
    case avFoundation = "avfoundation"
    /// The renderer receives HDR frames and tone maps them with CIToneMapHeadroom.
    case coreImage = "coreimage"
}

/// Hard-coded page for the spike. The order of `frames` is the stacking order.
public struct Collage {
    public static let pageSize = CGSize(width: 1080, height: 1920)

    public var frames: [CollageFrame]

    public init(frames: [CollageFrame]) {
        self.frames = frames
    }

    /// Up to three clips in the default stack of 3, and an optional photo overlapping the first two.
    public static func stack(clips: [URL], photo: URL? = nil) -> Collage {
        var frames = clips.prefix(3).enumerated().map { index, url in
            CollageFrame(rect: CGRect(x: 68, y: 68 + index * 600, width: 944, height: 584), media: .clip(url))
        }
        if let photo {
            frames.append(CollageFrame(rect: CGRect(x: 560, y: 460, width: 400, height: 400), media: .photo(photo)))
        }
        return Collage(frames: frames)
    }

    public func makeRendition(hdrConversion: HDRConversion = .avFoundation) async throws -> Rendition {
        try await RenditionBuilder(collage: self, hdrConversion: hdrConversion).build()
    }
}

public enum SpikeError: Error {
    case noClips
    case noVideoTrack(URL)
    case unreadablePhoto(URL)
    case exportFailed
}
