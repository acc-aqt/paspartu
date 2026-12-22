import CoreGraphics
import CoreImage
import ImageIO

/// Decodes a photo upright and only as large as its frame needs.
func loadPhoto(_ url: URL, filling size: CGSize) throws -> CIImage {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
          let width = properties[kCGImagePropertyPixelWidth] as? CGFloat,
          let height = properties[kCGImagePropertyPixelHeight] as? CGFloat
    else { throw SpikeError.unreadablePhoto(url) }
    let aspect = max(width, height) / min(width, height)
    let options: [CFString: Any] = [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceThumbnailMaxPixelSize: (max(size.width, size.height) * aspect).rounded(.up),
    ]
    guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
        throw SpikeError.unreadablePhoto(url)
    }
    return CIImage(cgImage: image)
}
