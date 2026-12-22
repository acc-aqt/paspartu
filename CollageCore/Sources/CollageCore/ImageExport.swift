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

struct ImageExport: Sendable {
    let project: Project
    let mediaStore: MediaStore
    let format: ImageFormat
    let scale: ImageScale

    @concurrent func write(to url: URL) async throws {
        let scale = CGFloat(scale.rawValue)
        guard !project.hasClips else { throw ExportError.containsClips }
        let photos = try await project.decodePhotos(from: mediaStore, scale: scale)
        let page = PageRenderer.shared.page(project, images: photos, scale: scale)
        try encode(page).write(to: url, options: .atomic)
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
    /// Only pages without clips can be exported as an image.
    case containsClips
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
