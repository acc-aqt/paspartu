import AVFoundation
import CoreImage

/// A project with clips, ready to play: `AVPlayer` plays it in the editor and `AVAssetReader` reads it for export.
/// The composition is the one clock for all clips. `@unchecked` because AVFoundation doesn't mark its immutable
/// compositions and audio mixes as sendable.
public struct Rendition: @unchecked Sendable {
    public enum Purpose: Sendable {
        /// Shows empty frames, and media that can't be read, as drop areas.
        case preview
        /// Leaves empty frames out, and fails if media can't be read, also in the middle of a clip.
        case export
    }

    public let composition: AVComposition
    public let videoComposition: AVVideoComposition
    public let audioMix: AVAudioMix
    private let clipTracks: ClipTracks
    private let content: PageContent
    private let scale: CGFloat
    private let instruction: PageInstruction

    /// `photos` has an image for every frame with a photo. `scale` is the number of output pixels per page pixel.
    /// `previous` saves work: as long as the clips are the same, its composition is used again, and only the drawing and
    /// the sound settings are new.
    static func make(
        _ project: Project, photos: [Frame.ID: CIImage], mediaStore: MediaStore, for purpose: Purpose,
        scale: CGFloat = 1, reusing previous: Rendition? = nil
    ) async throws -> Rendition {
        let content = PageContent(project: project, photos: photos)
        if let previous, previous.clipTracks.key == ClipTracks.Key(project) {
            let hasSameSound = previous.content.project.clips == project.clips
            return Rendition(
                content, clipTracks: previous.clipTracks,
                audioMix: hasSameSound ? previous.audioMix : previous.clipTracks.audioMix(for: project),
                purpose: purpose, scale: scale)
        }
        let clipTracks = try await ClipTracks.load(project, mediaStore: mediaStore, skipsUnreadable: purpose == .preview)
        return Rendition(
            content, clipTracks: clipTracks, audioMix: clipTracks.audioMix(for: project), purpose: purpose,
            scale: scale)
    }

    /// The same page with a still picture in place of one clip. It has the same `composition`.
    func showing(_ still: CIImage, in frame: Frame.ID) -> Rendition {
        var content = content
        content.clipStills = [frame: still]
        return Rendition(content, clipTracks: clipTracks, audioMix: audioMix, purpose: instruction.purpose, scale: scale)
    }

    private init(
        _ content: PageContent, clipTracks: ClipTracks, audioMix: AVAudioMix, purpose: Purpose, scale: CGFloat
    ) {
        self.scale = scale
        self.clipTracks = clipTracks
        self.content = content
        let project = content.project
        self.audioMix = audioMix
        composition = clipTracks.composition
        instruction = PageInstruction(
            timeRange: CMTimeRange(start: .zero, duration: project.videoDuration), content: content,
            pictures: clipTracks.pictures, purpose: purpose)
        videoComposition = AVVideoComposition(configuration: .init(
            colorPrimaries: AVVideoColorPrimaries_ITU_R_709_2,
            colorTransferFunction: AVVideoTransferFunction_ITU_R_709_2,
            colorYCbCrMatrix: AVVideoYCbCrMatrix_ITU_R_709_2,
            customVideoCompositorClass: PageCompositor.self,
            frameDuration: Project.videoFrameDuration,
            instructions: [instruction],
            renderSize: PageRenderer.outputRect(of: project, scale: scale).size))
    }

    func videoFrameTime(at seconds: TimeInterval) -> CMTime {
        content.project.videoFrameTime(at: seconds)
    }

    /// Draws `new` from the next frame on, without a new `videoComposition`. Both must have the same `composition`.
    func draw(_ new: Rendition) {
        instruction.content.withLock { $0 = new.content }
    }
}

extension Project {
    static let videoFrameDuration = CMTime(value: 1, timescale: CMTimeScale(framesPerSecond))

    var videoDuration: CMTime {
        CMTime(value: CMTimeValue(frameCount), timescale: CMTimeScale(Self.framesPerSecond))
    }

    /// The start of the video frame shown at this time. There is no picture at the very end, so the end gives the last one.
    func videoFrameTime(at seconds: TimeInterval) -> CMTime {
        let frame = Int((seconds * Double(Self.framesPerSecond) + 0.001).rounded(.down))
        return CMTime(
            value: CMTimeValue(min(max(frame, 0), frameCount - 1)), timescale: CMTimeScale(Self.framesPerSecond))
    }
}

extension Editor {
    /// The preview builds its own with `PagePreview`, from the photos it has already decoded.
    public func makeRendition(for purpose: Rendition.Purpose = .export) async throws -> Rendition {
        // The project can change while the photos are decoded.
        let project = project
        let photos = try await project.decodePhotos(from: mediaStore, scale: 1)
        return try await Rendition.make(project, photos: photos, mediaStore: mediaStore, for: purpose)
    }
}
