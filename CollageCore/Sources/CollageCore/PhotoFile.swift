import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Reads photos upright, whatever orientation the file stores.
public struct PhotoFile: Sendable {
    public static let supportedTypes: [UTType] = [.jpeg, .png, .webP, .heic, .heif]

    let url: URL

    func validatedPixelSize() throws -> CGSize {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let identifier = CGImageSourceGetType(source) as String?,
              let type = UTType(identifier)
        else { throw unreadableError() }
        guard Self.supportedTypes.contains(type) else { throw unsupportedError(for: type) }
        guard let size = uprightPixelSize(of: source), thumbnail(of: source, longestSide: 64) != nil
        else { throw ImportError.unreadableFile }
        return size
    }

    /// Decodes the photo with its longest side at `longestSide` pixels, or at full size if the file is smaller.
    @concurrent func decode(longestSide: CGFloat) async throws -> CGImage {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = thumbnail(of: source, longestSide: longestSide)
        else { throw ImportError.unreadableFile }
        return image
    }

    /// A damaged photo is worth a different message than a file that never was a supported photo.
    private func unreadableError() -> ImportError {
        guard let type = typeOfName, Self.supportedTypes.contains(type) else { return unsupportedError(for: typeOfName) }
        return .unreadableFile
    }

    /// The name counts too, because the system doesn't recognize the raw files of every camera.
    private func unsupportedError(for type: UTType?) -> ImportError {
        let isRaw = [type, typeOfName].contains { $0?.conforms(to: .rawImage) ?? false }
        return isRaw ? .rawPhoto : .unsupportedFormat
    }

    private var typeOfName: UTType? { UTType(filenameExtension: url.pathExtension) }

    private func uprightPixelSize(of source: CGImageSource) -> CGSize? {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? CGFloat,
              let height = properties[kCGImagePropertyPixelHeight] as? CGFloat,
              width > 0, height > 0
        else { return nil }
        let orientation = (properties[kCGImagePropertyOrientation] as? UInt32).flatMap(CGImagePropertyOrientation.init)
        switch orientation {
        case .left, .leftMirrored, .right, .rightMirrored: return CGSize(width: height, height: width)
        default: return CGSize(width: width, height: height)
        }
    }

    private func thumbnail(of source: CGImageSource, longestSide: CGFloat) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: longestSide.rounded(.up),
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
