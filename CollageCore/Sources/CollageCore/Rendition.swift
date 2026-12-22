import AVFoundation
import CoreImage

/// A project with clips, ready to play: `AVPlayer` plays it in the editor and `AVAssetReader` reads it for export.
/// The composition is the one clock for all clips. `@unchecked` because AVFoundation doesn't mark its immutable
/// compositions and audio mixes as sendable.
public struct Rendition: @unchecked Sendable {
    public enum Purpose: Sendable {
        /// Shows empty frames, and media that can't be read, as drop areas.
        case preview
        /// Leaves empty frames out, and fails if media can't be read.
        case export
    }

    public let composition: AVComposition
    public let videoComposition: AVVideoComposition
    public let audioMix: AVAudioMix
    let clipTracks: ClipTracks

    /// `photos` has an image for every frame with a photo. `previous` saves work: as long as the clips are the same,
    /// its composition is used again, and only the drawing and the sound settings are new.
    static func make(
        _ project: Project, photos: [Frame.ID: CIImage], mediaStore: MediaStore, for purpose: Purpose,
        reusing previous: Rendition? = nil
    ) async throws -> Rendition {
        if let previous, previous.clipTracks.key == ClipTracks.Key(project) {
            return Rendition(project, photos: photos, clipTracks: previous.clipTracks, purpose: purpose)
        }
        let clipTracks = try await ClipTracks.load(project, mediaStore: mediaStore, skipsUnreadable: purpose == .preview)
        return Rendition(project, photos: photos, clipTracks: clipTracks, purpose: purpose)
    }

    private init(_ project: Project, photos: [Frame.ID: CIImage], clipTracks: ClipTracks, purpose: Purpose) {
        self.clipTracks = clipTracks
        composition = clipTracks.composition
        let instruction = PageInstruction(
            timeRange: CMTimeRange(start: .zero, duration: project.videoDuration), project: project, photos: photos,
            pictures: clipTracks.pictures, showsDropAreas: purpose == .preview)
        videoComposition = AVVideoComposition(configuration: .init(
            colorPrimaries: AVVideoColorPrimaries_ITU_R_709_2,
            colorTransferFunction: AVVideoTransferFunction_ITU_R_709_2,
            colorYCbCrMatrix: AVVideoYCbCrMatrix_ITU_R_709_2,
            customVideoCompositorClass: PageCompositor.self,
            frameDuration: Project.videoFrameDuration,
            instructions: [instruction],
            renderSize: project.pageSize))
        audioMix = clipTracks.audioMix(for: project)
    }
}

extension Project {
    static let videoFrameDuration = CMTime(value: 1, timescale: CMTimeScale(framesPerSecond))

    var videoDuration: CMTime {
        CMTime(value: CMTimeValue(frameCount), timescale: CMTimeScale(Self.framesPerSecond))
    }
}

extension Editor {
    /// The preview builds its own with `PagePreview`, from the photos it has already decoded.
    public func makeRendition(for purpose: Rendition.Purpose = .export) async throws -> Rendition {
        let photos = try await project.decodePhotos(from: mediaStore, scale: 1)
        return try await Rendition.make(project, photos: photos, mediaStore: mediaStore, for: purpose)
    }
}
