import CoreGraphics
import CoreImage
import Foundation
import Observation

/// The page as the editor shows it. Decoding and drawing happen in the background; while one picture is being made,
/// newer requests replace older ones, so the preview keeps up during a drag.
@MainActor @Observable public final class PagePreview {
    /// The page while it has no clips.
    public private(set) var image: CGImage?
    /// False while `image` still lacks media that is being decoded or can't be read.
    public private(set) var showsAllMedia = false
    /// Shows the page while it has clips.
    public let playback = PagePlayer()

    private struct Request: Equatable {
        var project: Project
        var scale: CGFloat
        var clipTime: TimeInterval?
    }

    /// A photo, or a clip as a still picture.
    private struct Picture {
        var image: CIImage
        var longestSide: CGFloat
        var clipTime: TimeInterval?
    }

    @ObservationIgnored private let mediaStore: MediaStore
    @ObservationIgnored private var rendition: Rendition?
    @ObservationIgnored private var request: Request?
    @ObservationIgnored private var pictures: [String: Picture] = [:]
    @ObservationIgnored private var loadingFiles: Set<String> = []
    @ObservationIgnored private var unreadableFiles: Set<String> = []
    @ObservationIgnored private var needsDrawing = false
    @ObservationIgnored private var isDrawing = false

    public init(mediaStore: MediaStore) {
        self.mediaStore = mediaStore
    }

    /// `scale` is the number of screen pixels per page pixel. With a `clipTime`, clips are not played: `image` shows them
    /// as they look at that time.
    public func show(_ project: Project, scale: CGFloat, clipTime: TimeInterval? = nil) {
        let newRequest = Request(project: project, scale: scale, clipTime: clipTime)
        guard scale > 0, newRequest != request else { return }
        request = newRequest
        update()
    }

    private func update() {
        loadMissingPictures()
        needsDrawing = true
        guard !isDrawing else { return }
        isDrawing = true
        Task { await drawUntilUpToDate() }
    }

    private func drawUntilUpToDate() async {
        while needsDrawing, let request {
            needsDrawing = false
            if !(await play(request)) { await draw(request) }
        }
        isDrawing = false
    }

    private func draw(_ request: Request) async {
        let images = images(for: request.project)
        image = await PageRenderer.shared.editorImage(request.project, images: images, scale: request.scale)
        showsAllMedia = request.project.frames.allSatisfy { $0.media == nil || images[$0.id] != nil }
        rendition = nil
        playback.clear()
    }

    /// Returns false if there is nothing to play.
    private func play(_ request: Request) async -> Bool {
        let project = request.project
        guard project.hasClips, request.clipTime == nil, let new = try? await Rendition.make(
            project, photos: images(for: project), mediaStore: mediaStore, for: .preview, reusing: rendition)
        else { return false }
        rendition = new
        await playback.show(new)
        return true
    }

    private func images(for project: Project) -> [Frame.ID: CIImage] {
        project.frames.reduce(into: [:]) { images, frame in
            images[frame.id] = frame.media.flatMap { pictures[$0.file]?.image }
        }
    }

    private func loadMissingPictures() {
        guard let request else { return }
        let neededSizes = longestSides(for: request)
        pictures = pictures.filter { neededSizes[$0.key] != nil }
        for (media, longestSide) in neededSizes.values
        where !loadingFiles.contains(media.file) && !unreadableFiles.contains(media.file)
            && !hasPicture(of: media, longestSide: longestSide, clipTime: request.clipTime) {
            loadingFiles.insert(media.file)
            Task { await load(media, longestSide: longestSide, clipTime: request.clipTime) }
        }
    }

    private func hasPicture(of media: Media, longestSide: CGFloat, clipTime: TimeInterval?) -> Bool {
        guard let picture = pictures[media.file], picture.longestSide >= longestSide else { return false }
        return media.clip == nil || picture.clipTime == clipTime
    }

    /// Rounded up in steps, so that resizing the window does not decode the photo again for every pixel.
    private func longestSides(for request: Request) -> [String: (media: Media, longestSide: CGFloat)] {
        request.project.frames.reduce(into: [:]) { sizes, frame in
            guard let media = frame.media, media.clip == nil || request.clipTime != nil else { return }
            let step: CGFloat = 512
            let needed = (frame.longestMediaSide(of: media, scale: request.scale) / step).rounded(.up) * step
            let available = max(media.pixelSize.width, media.pixelSize.height)
            sizes[media.file] = (media, max(min(needed, available), sizes[media.file]?.longestSide ?? 0))
        }
    }

    private func load(_ media: Media, longestSide: CGFloat, clipTime: TimeInterval?) async {
        do {
            let image = try await mediaStore.picture(of: media, at: clipTime ?? 0, longestSide: longestSide)
            pictures[media.file] = Picture(
                image: CIImage(cgImage: image), longestSide: longestSide, clipTime: clipTime)
        } catch {
            unreadableFiles.insert(media.file)
        }
        loadingFiles.remove(media.file)
        update()
    }
}
