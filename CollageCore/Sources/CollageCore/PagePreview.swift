import CoreGraphics
import CoreImage
import Foundation
import Observation

/// The page as the editor shows it. Decoding and drawing happen in the background; while one picture is being made,
/// newer requests replace older ones, so the preview keeps up during a drag.
@MainActor @Observable public final class PagePreview {
    /// The page while it has no clips.
    public private(set) var image: CGImage?
    /// Shows the page while it has clips.
    public let playback = PagePlayer()

    private struct Request: Equatable {
        var project: Project
        var scale: CGFloat
    }

    private struct Photo {
        var image: CIImage
        var longestSide: CGFloat
    }

    @ObservationIgnored private let mediaStore: MediaStore
    @ObservationIgnored private var rendition: Rendition?
    @ObservationIgnored private var request: Request?
    @ObservationIgnored private var photos: [String: Photo] = [:]
    @ObservationIgnored private var loadingFiles: Set<String> = []
    @ObservationIgnored private var unreadableFiles: Set<String> = []
    @ObservationIgnored private var needsDrawing = false
    @ObservationIgnored private var isDrawing = false

    public init(mediaStore: MediaStore) {
        self.mediaStore = mediaStore
    }

    /// `scale` is the number of screen pixels per page pixel.
    public func show(_ project: Project, scale: CGFloat) {
        let newRequest = Request(project: project, scale: scale)
        guard scale > 0, newRequest != request else { return }
        request = newRequest
        update()
    }

    private func update() {
        loadMissingPhotos()
        needsDrawing = true
        guard !isDrawing else { return }
        isDrawing = true
        Task { await drawUntilUpToDate() }
    }

    private func drawUntilUpToDate() async {
        while needsDrawing, let request {
            needsDrawing = false
            if !(await play(request.project)) { await draw(request) }
        }
        isDrawing = false
    }

    private func draw(_ request: Request) async {
        image = await PageRenderer.shared.editorImage(
            request.project, images: images(for: request.project), scale: request.scale)
        rendition = nil
        playback.clear()
    }

    /// Returns false if there is nothing to play.
    private func play(_ project: Project) async -> Bool {
        guard project.hasClips, let new = try? await Rendition.make(
            project, photos: images(for: project), mediaStore: mediaStore, for: .preview, reusing: rendition)
        else { return false }
        rendition = new
        await playback.show(new)
        return true
    }

    private func images(for project: Project) -> [Frame.ID: CIImage] {
        project.frames.reduce(into: [:]) { images, frame in
            images[frame.id] = frame.media.flatMap { photos[$0.file]?.image }
        }
    }

    private func loadMissingPhotos() {
        guard let request else { return }
        let neededSizes = longestSides(for: request)
        photos = photos.filter { neededSizes[$0.key] != nil }
        for (media, longestSide) in neededSizes.values
        where !loadingFiles.contains(media.file) && !unreadableFiles.contains(media.file)
            && (photos[media.file]?.longestSide ?? 0) < longestSide {
            loadingFiles.insert(media.file)
            Task { await load(media, longestSide: longestSide) }
        }
    }

    /// Rounded up in steps, so that resizing the window does not decode the photo again for every pixel.
    private func longestSides(for request: Request) -> [String: (media: Media, longestSide: CGFloat)] {
        request.project.frames.reduce(into: [:]) { sizes, frame in
            guard let media = frame.media, media.clip == nil else { return }
            let step: CGFloat = 512
            let needed = (frame.longestMediaSide(of: media, scale: request.scale) / step).rounded(.up) * step
            let available = max(media.pixelSize.width, media.pixelSize.height)
            sizes[media.file] = (media, max(min(needed, available), sizes[media.file]?.longestSide ?? 0))
        }
    }

    private func load(_ media: Media, longestSide: CGFloat) async {
        do {
            let image = try await PhotoFile(url: mediaStore.url(for: media)).decode(longestSide: longestSide)
            photos[media.file] = Photo(image: CIImage(cgImage: image), longestSide: longestSide)
        } catch {
            unreadableFiles.insert(media.file)
        }
        loadingFiles.remove(media.file)
        update()
    }
}
