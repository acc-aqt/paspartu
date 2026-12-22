import CoreGraphics
import CoreImage
import Foundation
import Observation

/// The page as the editor shows it. Decoding and drawing happen in the background; while one picture is being made,
/// newer requests replace older ones, so the preview keeps up during a drag.
@MainActor @Observable public final class PagePreview {
    /// The page while it is not played: without clips, or with clips at a `clipTime`.
    public private(set) var image: CGImage?
    /// False while `image` still lacks media that is being decoded or can't be read.
    public private(set) var showsAllMedia = false
    /// Shows the page while it has clips.
    public let playback = PagePlayer()

    private struct Request: Equatable {
        var project: Project
        var scale: CGFloat
        var clipTime: TimeInterval?
        var trimming: ActiveTrim?
    }

    /// Frames that show the same photo share its picture. Clips can differ in the part they show.
    private struct PictureKey: Hashable {
        let file: String
        let clip: ClipPlayback?

        init(_ media: Media) {
            file = media.file
            clip = ClipPlayback(media)
        }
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
    @ObservationIgnored private var pictures: [PictureKey: Picture] = [:]
    @ObservationIgnored private var loadingPictures: Set<PictureKey> = []
    @ObservationIgnored private var unreadableFiles: Set<String> = []
    @ObservationIgnored private var needsDrawing = false
    @ObservationIgnored private var isDrawing = false
    @ObservationIgnored private var isRestingForTrim = false

    public init(mediaStore: MediaStore) {
        self.mediaStore = mediaStore
    }

    /// `scale` is the number of screen pixels per page pixel. With a `clipTime`, clips are not played: `image` shows them
    /// as they look at that time. While a trim point is dragged, playback rests and its clip shows the picture at that
    /// point. The page plays the new part when the drag has ended.
    public func show(
        _ project: Project, scale: CGFloat, clipTime: TimeInterval? = nil, trimming: ActiveTrim? = nil
    ) {
        let newRequest = Request(project: project, scale: scale, clipTime: clipTime, trimming: trimming)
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
            if let trimming = request.trimming, let rendition {
                playback.startScrubbing()
                isRestingForTrim = true
                await showTrimPoint(trimming, of: request, on: rendition)
            } else {
                if !(await play(request)) { await draw(request) }
                if isRestingForTrim { playback.endScrubbing() }
                isRestingForTrim = false
            }
        }
        isDrawing = false
    }

    /// Keeps the player and its clips, which would take too long to replace at every step of a drag.
    private func showTrimPoint(_ trim: ActiveTrim, of request: Request, on rendition: Rendition) async {
        guard let frame = request.project.frame(withID: trim.frame), let media = frame.media,
              let picture = try? await mediaStore.trimPicture(
                of: media, at: trim.edge, longestSide: frame.longestMediaSide(of: media, scale: request.scale))
        else { return }
        await playback.show(rendition.showing(CIImage(cgImage: picture), in: frame.id))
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
            images[frame.id] = frame.media.flatMap { pictures[PictureKey($0)]?.image }
        }
    }

    private func loadMissingPictures() {
        guard let request else { return }
        let neededSizes = longestSides(for: request)
        pictures = pictures.filter { neededSizes[$0.key] != nil }
        for (media, longestSide) in neededSizes.values
        where !loadingPictures.contains(PictureKey(media)) && !unreadableFiles.contains(media.file)
            && !hasPicture(of: media, longestSide: longestSide, clipTime: request.clipTime) {
            loadingPictures.insert(PictureKey(media))
            Task { await load(media, longestSide: longestSide, clipTime: request.clipTime) }
        }
    }

    private func hasPicture(of media: Media, longestSide: CGFloat, clipTime: TimeInterval?) -> Bool {
        guard let picture = pictures[PictureKey(media)], picture.longestSide >= longestSide else { return false }
        return media.clip == nil || picture.clipTime == clipTime
    }

    /// Rounded up in steps, so that resizing the window does not decode the photo again for every pixel.
    private func longestSides(for request: Request) -> [PictureKey: (media: Media, longestSide: CGFloat)] {
        request.project.frames.reduce(into: [:]) { sizes, frame in
            guard let media = frame.media, media.clip == nil || request.clipTime != nil else { return }
            let step: CGFloat = 512
            let needed = (frame.longestMediaSide(of: media, scale: request.scale) / step).rounded(.up) * step
            let available = max(media.pixelSize.width, media.pixelSize.height)
            let key = PictureKey(media)
            sizes[key] = (media, max(min(needed, available), sizes[key]?.longestSide ?? 0))
        }
    }

    private func load(_ media: Media, longestSide: CGFloat, clipTime: TimeInterval?) async {
        do {
            let image = try await mediaStore.picture(of: media, at: clipTime ?? 0, longestSide: longestSide)
            pictures[PictureKey(media)] = Picture(
                image: CIImage(cgImage: image), longestSide: longestSide, clipTime: clipTime)
        } catch {
            unreadableFiles.insert(media.file)
        }
        loadingPictures.remove(PictureKey(media))
        update()
    }
}
