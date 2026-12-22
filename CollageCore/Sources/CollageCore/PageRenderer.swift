import CoreGraphics
import CoreImage
import ImageIO

/// The one renderer for the page. The editor's page view, image export, video preview and video export all use it.
///
/// Media comes in as one upright image per frame, at any resolution, so a photo and the current picture of a clip are
/// drawn the same way.
public struct PageRenderer: Sendable {
    public static let shared = PageRenderer()

    /// Color space for still images and the editor. It has the same primaries as BT.709 video, so colors match.
    static let imageColorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    /// The curve AVFoundation uses for BT.709 video. `CGColorSpace.itur_709` would wash out the page (ADR 0001).
    private static let videoColorSpace = CGColorSpace(name: CGColorSpace.coreMedia709)!
    private static let dropAreaColor = CIColor(red: 0.9, green: 0.9, blue: 0.9)

    let context = CIContext(options: [.cacheIntermediates: false, .name: "page"])

    /// Draws the page with `scale` output pixels per page pixel. Frames without an image are left out, or shown as
    /// drop areas in the editor.
    public func page(
        _ project: Project, images: [Frame.ID: CIImage], scale: CGFloat, showsDropAreas: Bool = false
    ) -> CIImage {
        let bounds = Self.outputRect(of: project, scale: scale)
        let background = CIColor(
            red: project.background.red, green: project.background.green, blue: project.background.blue)
        return project.frames.reduce(CIImage(color: background).cropped(to: bounds)) { page, frame in
            let target = pixelRect(of: frame, scale: scale, pageHeight: bounds.height)
            if let image = images[frame.id] {
                return place(image, of: frame, in: target, pageHeight: bounds.height)
                    .composited(over: page).cropped(to: bounds)
            }
            guard showsDropAreas else { return page }
            return CIImage(color: Self.dropAreaColor).cropped(to: target).composited(over: page).cropped(to: bounds)
        }
    }

    /// Draws one BT.709 video frame. The page fills the width of the buffer.
    public func render(
        _ project: Project, images: [Frame.ID: CIImage], showsDropAreas: Bool = false, into buffer: CVPixelBuffer
    ) {
        let scale = CGFloat(CVPixelBufferGetWidth(buffer)) / project.pageSize.width
        let page = page(project, images: images, scale: scale, showsDropAreas: showsDropAreas)
        context.render(page, to: buffer, bounds: page.extent, colorSpace: Self.videoColorSpace)
        // The names of the primaries and the curve are not enough: the screen would show them with another curve.
        CVBufferSetAttachment(buffer, kCVImageBufferCGColorSpaceKey, Self.videoColorSpace, .shouldPropagate)
    }

    /// A copy of a video frame drawn by `render`, in the colors of still images.
    func still(from buffer: CVPixelBuffer) -> CGImage? {
        let page = CIImage(cvPixelBuffer: buffer)
        return context.createCGImage(
            page, from: page.extent, format: .RGBA8, colorSpace: Self.imageColorSpace, deferred: false)
    }

    @concurrent func editorImage(
        _ project: Project, images: [Frame.ID: CIImage], scale: CGFloat
    ) async -> CGImage? {
        let page = page(project, images: images, scale: scale, showsDropAreas: true)
        return context.createCGImage(
            page, from: page.extent, format: .RGBA8, colorSpace: Self.imageColorSpace, deferred: false)
    }

    static func outputRect(of project: Project, scale: CGFloat) -> CGRect {
        CGRect(
            x: 0, y: 0, width: (project.pageSize.width * scale).rounded(),
            height: (project.pageSize.height * scale).rounded())
    }

    /// Whole output pixels keep frame edges sharp. Core Image has its origin at the bottom left.
    private func pixelRect(of frame: Frame, scale: CGFloat, pageHeight: CGFloat) -> CGRect {
        let left = (frame.rect.minX * scale).rounded()
        let right = (frame.rect.maxX * scale).rounded()
        let top = (frame.rect.minY * scale).rounded()
        let bottom = (frame.rect.maxY * scale).rounded()
        return CGRect(x: left, y: pageHeight - bottom, width: right - left, height: bottom - top)
    }

    private func place(_ upright: CIImage, of frame: Frame, in target: CGRect, pageHeight: CGFloat) -> CIImage {
        let image = upright.oriented(frame.crop.rotation.orientation)
        let extent = image.extent
        let mediaRect = frame.crop
            .mediaRect(for: upright.extent.size, in: target.flipped(in: pageHeight))
            .flipped(in: pageHeight)
        let transform = CGAffineTransform(translationX: -extent.minX, y: -extent.minY)
            .concatenating(CGAffineTransform(
                scaleX: mediaRect.width / extent.width, y: mediaRect.height / extent.height))
            .concatenating(CGAffineTransform(translationX: mediaRect.minX, y: mediaRect.minY))
        return image.clampedToExtent().transformed(by: transform, highQualityDownsample: true).cropped(to: target)
    }
}

private extension CGRect {
    /// Converts between an origin at the top left and one at the bottom left.
    func flipped(in height: CGFloat) -> CGRect {
        CGRect(x: minX, y: height - maxY, width: width, height: self.height)
    }
}

private extension Rotation {
    var orientation: CGImagePropertyOrientation {
        switch self {
        case .none: .up
        case .clockwise: .right
        case .upsideDown: .down
        case .counterclockwise: .left
        }
    }
}
