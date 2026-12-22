import AVFoundation
import CoreImage

/// What both the preview player and the exporter play: one composition (the clock) and one renderer.
public struct Rendition {
    public static let frameDuration = CMTime(value: 1, timescale: 30)

    public let composition: AVComposition
    public let videoComposition: AVVideoComposition

    public var duration: CMTime { composition.duration }
    public var frameCount: Int { Int((duration.seconds * 30).rounded()) }
}

struct RenditionBuilder {
    let collage: Collage
    let hdrConversion: HDRConversion

    func build() async throws -> Rendition {
        let clips = try await loadClips()
        guard let longest = clips.map(\.timeRange.duration).max() else { throw SpikeError.noClips }
        let frameCount = (longest.seconds * 30 + 0.001).rounded(.down)
        let duration = CMTime(value: CMTimeValue(frameCount), timescale: 30)

        let composition = AVMutableComposition()
        var layers: [RenderLayer] = []
        var nextClip = 0
        for frame in collage.frames {
            switch frame.media {
            case .photo(let url):
                layers.append(RenderLayer(rect: frame.rect, content: .photo(try loadPhoto(url, filling: frame.rect.size))))
            case .clip:
                let clip = clips[nextClip]
                let trackID = try insertLooping(clip.track, range: clip.timeRange, until: duration, into: composition)
                layers.append(RenderLayer(rect: frame.rect, content: .clip(trackID: trackID, transform: clip.transform)))
                if nextClip == 0, let audio = clip.audio {
                    _ = try insertLooping(audio, range: clip.timeRange, until: duration, into: composition)
                }
                nextClip += 1
            }
        }

        let videoComposition = AVVideoComposition(configuration: .init(
            colorPrimaries: AVVideoColorPrimaries_ITU_R_709_2,
            colorTransferFunction: AVVideoTransferFunction_ITU_R_709_2,
            colorYCbCrMatrix: AVVideoYCbCrMatrix_ITU_R_709_2,
            customVideoCompositorClass: hdrConversion == .coreImage ? HDRInputCompositor.self : CollageCompositor.self,
            frameDuration: Rendition.frameDuration,
            instructions: [CollageInstruction(
                timeRange: CMTimeRange(start: .zero, duration: duration), layers: layers)],
            renderSize: Collage.pageSize))
        return Rendition(composition: composition, videoComposition: videoComposition)
    }

    private struct Clip {
        /// Tracks only reference their asset weakly; without this, insertTimeRange fails with -12780.
        let asset: AVAsset
        let track: AVAssetTrack
        let audio: AVAssetTrack?
        let timeRange: CMTimeRange
        let transform: CGAffineTransform
    }

    private func loadClips() async throws -> [Clip] {
        var clips: [Clip] = []
        for case .clip(let url) in collage.frames.map(\.media) {
            let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
            guard let track = try await asset.loadTracks(withMediaType: .video).first else {
                throw SpikeError.noVideoTrack(url)
            }
            let audio = try await asset.loadTracks(withMediaType: .audio).first
            let (timeRange, transform) = try await track.load(.timeRange, .preferredTransform)
            clips.append(Clip(asset: asset, track: track, audio: audio, timeRange: timeRange, transform: transform))
        }
        return clips
    }

    /// Repeats the clip's range on its own composition track, so looping needs no logic in the renderer.
    private func insertLooping(
        _ source: AVAssetTrack, range: CMTimeRange, until end: CMTime, into composition: AVMutableComposition
    ) throws -> CMPersistentTrackID {
        guard let track = composition.addMutableTrack(
            withMediaType: source.mediaType, preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw SpikeError.exportFailed }
        var cursor = CMTime.zero
        while cursor < end {
            let length = min(range.duration, end - cursor)
            try track.insertTimeRange(CMTimeRange(start: range.start, duration: length), of: source, at: cursor)
            cursor = cursor + length
        }
        return track.trackID
    }
}
