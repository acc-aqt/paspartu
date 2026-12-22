import CoreGraphics
import CoreImage
import Foundation

public enum ImageFormat: String, CaseIterable, Sendable {
    case jpg
    case png
}

public enum ImageScale: Int, CaseIterable, Sendable {
    case x1 = 1
    case x2 = 2
}

extension Editor {
    /// Exports the page as it is now. A page with clips is drawn as it looks in the video at `time`. Cancelling the
    /// task or a failure leaves nothing behind, and keeps an existing file at `url`.
    public func exportImage(
        format: ImageFormat, scale: ImageScale, at time: TimeInterval = 0, to url: URL
    ) async throws {
        let export = ImageExport(project: project, mediaStore: mediaStore, format: format, scale: scale, time: time)
        let destination = ExportDestination(url: url)
        try await destination.export { try await export.write(to: destination) }
    }
}

private struct ImageExport: Sendable {
    let project: Project
    let mediaStore: MediaStore
    let format: ImageFormat
    let scale: ImageScale
    let time: TimeInterval

    @concurrent func write(to destination: ExportDestination) async throws {
        let image = try encode(try await page())
        try Task.checkCancellation()
        try destination.save { try SafeFile.write(image, to: $0) }
    }

    private func page() async throws -> CIImage {
        let scale = CGFloat(scale.rawValue)
        let photos = try await project.decodePhotos(from: mediaStore, scale: scale)
        guard project.hasClips else { return PageRenderer.shared.page(project, images: photos, scale: scale) }
        let rendition = try await Rendition.make(
            project, photos: photos, mediaStore: mediaStore, for: .export, scale: scale)
        return CIImage(cgImage: try await rendition.still(at: time))
    }

    private func encode(_ page: CIImage) throws -> Data {
        let context = PageRenderer.shared.context
        let colorSpace = PageRenderer.imageColorSpace
        let data = switch format {
        case .jpg:
            context.jpegRepresentation(of: page, colorSpace: colorSpace, options: [
                CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): 0.95,
            ])
        case .png:
            context.pngRepresentation(of: page, format: .RGBA8, colorSpace: colorSpace)
        }
        guard let data else { throw ExportError.renderingFailed }
        return data
    }
}

public enum ExportError: Error, Equatable {
    case renderingFailed
    /// A photo or clip is damaged or missing. Not every failure tells which one, and old projects have no names.
    case unreadableMedia(name: String?)
    case diskFull
    /// The folder is missing or protected, or an existing file is.
    case destinationNotWritable
}

extension Project {
    /// The photos of all frames, as large as they are shown with `scale` output pixels per page pixel.
    @concurrent func decodePhotos(from mediaStore: MediaStore, scale: CGFloat) async throws -> [Frame.ID: CIImage] {
        var photos: [Frame.ID: CIImage] = [:]
        for frame in frames {
            guard let media = frame.media, media.clip == nil else { continue }
            let photo = PhotoFile(url: mediaStore.url(for: media))
            do {
                photos[frame.id] = CIImage(cgImage: try await photo.decode(
                    longestSide: frame.longestMediaSide(of: media, scale: scale)))
            } catch {
                throw ExportError.unreadableMedia(name: media.name)
            }
        }
        return photos
    }
}

extension Frame {
    /// The longest side the media needs, in output pixels, to look sharp in this frame.
    func longestMediaSide(of media: Media, scale: CGFloat) -> CGFloat {
        let rect = crop.mediaRect(for: media.pixelSize, in: rect)
        return max(rect.width, rect.height) * scale
    }
}
