import AVFoundation
import CoreImage

/// Reads the drawn page, one video frame after the other for a video, or a single one for a still.
extension Rendition {
    /// `composition` is this rendition's own, or a copy of it with more tracks.
    func videoOutput(of composition: AVComposition) -> AVAssetReaderOutput {
        let output = AVAssetReaderVideoCompositionOutput(
            videoTracks: composition.tracks(withMediaType: .video),
            videoSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        output.videoComposition = videoComposition
        output.alwaysCopiesSampleData = false
        return output
    }

    /// The video frame shown at this time. `AVAssetImageGenerator` would do the same, but hides why it fails.
    func still(at seconds: TimeInterval) async throws -> CGImage {
        let reader = try AVAssetReader(asset: composition)
        reader.timeRange = CMTimeRange(start: videoFrameTime(at: seconds), duration: Project.videoFrameDuration)
        let frames = reader.outputProvider(for: videoOutput(of: composition))
        try reader.start()
        defer { reader.cancelReading() }
        // If no clip has a picture, nothing is drawn at all.
        guard let frame = try await frames.nextSample() else { throw ExportError.unreadableMedia(name: nil) }
        let image = frame.withUnsafeSampleBuffer { sample in
            sample.imageBuffer.flatMap { PageRenderer.shared.still(from: $0) }
        }
        guard let image else { throw ExportError.renderingFailed }
        return image
    }
}

/// `next()` blocks its thread until AVFoundation has a sample. Swift's own threads are few, and with several exports at
/// once all of them could wait for work that needs one of them.
private let readingQueue = DispatchQueue(label: "reading", qos: .userInitiated, attributes: .concurrent)

extension AVAssetReaderOutput.Provider<CMReadySampleBuffer<CMSampleBuffer.DynamicContent>> {
    func nextSample() async throws -> CMReadySampleBuffer<CMSampleBuffer.DynamicContent>? {
        do {
            return try await withTaskExecutorPreference(readingQueue) { try await next() }
        } catch let error as AVError
            where [.invalidSampleCursor, .decodeFailed, .fileFailedToParse, .contentIsUnavailable].contains(error.code) {
            throw ExportError.unreadableMedia(name: nil)
        }
    }
}
