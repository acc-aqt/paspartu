import AVFoundation
import CoreImage
import Synchronization

/// What is drawn around and besides the clips' current pictures.
struct PageContent: Sendable {
    let project: Project
    var photos: [Frame.ID: CIImage]
    /// Shown instead of what a clip is playing.
    var clipStills: [Frame.ID: CIImage] = [:]
}

/// Everything needed to draw the page at any time, except the current pictures of the clips.
final class PageInstruction: NSObject, AVVideoCompositionInstructionProtocol, Sendable {
    let timeRange: CMTimeRange
    let content: Mutex<PageContent>
    let pictures: [Frame.ID: ClipTracks.Picture]
    let purpose: Rendition.Purpose

    let enablePostProcessing = false
    let containsTweening = true
    let passthroughTrackID = kCMPersistentTrackID_Invalid
    var requiredSourceTrackIDs: [NSValue]? { pictures.values.map { NSNumber(value: $0.trackID) } }

    init(
        timeRange: CMTimeRange, content: PageContent, pictures: [Frame.ID: ClipTracks.Picture],
        purpose: Rendition.Purpose
    ) {
        self.timeRange = timeRange
        self.content = Mutex(content)
        self.pictures = pictures
        self.purpose = purpose
    }
}

/// Hands the clips' current pictures to `PageRenderer`. AVFoundation creates one for each player or reader.
final class PageCompositor: NSObject, AVVideoCompositing, @unchecked Sendable {
    private let queue = DispatchQueue(label: "page.compositor", qos: .userInteractive)
    /// Used only on `queue`.
    private let converter = SDRConverter()

    // All three are needed to get the clips' pictures as they are. `SDRConverter` and Core Image convert them.
    var supportsWideColorSourceFrames: Bool { true }
    var supportsHDRSourceFrames: Bool { true }
    var canConformColorOfSourceFrames: Bool { true }

    var sourcePixelBufferAttributes: [String: any Sendable]? {
        [kCVPixelBufferPixelFormatTypeKey as String: [
            kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange,
            kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
            kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
        ]]
    }

    var requiredPixelBufferAttributesForRenderContext: [String: any Sendable] {
        [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
    }

    func renderContextChanged(_ newRenderContext: AVVideoCompositionRenderContext) {}

    func startRequest(_ request: AVAsynchronousVideoCompositionRequest) {
        queue.async { [self] in
            guard let instruction = request.videoCompositionInstruction as? PageInstruction,
                  let output = request.renderContext.newPixelBuffer()
            else { return request.finish(with: ExportError.renderingFailed) }
            let content = instruction.content.withLock { $0 }
            var images = content.photos
            for (frameID, picture) in instruction.pictures {
                if let still = content.clipStills[frameID] {
                    images[frameID] = still
                    continue
                }
                do {
                    images[frameID] = picture.upright(try sdrPicture(of: frameID, from: picture.trackID, for: request, content))
                } catch where instruction.purpose == .preview {
                    continue
                } catch {
                    return request.finish(with: error)
                }
            }
            PageRenderer.shared.render(
                content.project, images: images, showsDropAreas: instruction.purpose == .preview, into: output)
            request.finish(withComposedVideoFrame: output)
        }
    }

    private func sdrPicture(
        of frameID: Frame.ID, from trackID: CMPersistentTrackID, for request: AVAsynchronousVideoCompositionRequest,
        _ content: PageContent
    ) throws -> CVPixelBuffer {
        guard let source = request.sourceFrame(byTrackID: trackID) else {
            throw ExportError.unreadableMedia(name: content.project.frames.first { $0.id == frameID }?.media?.name)
        }
        return try converter.sdr(source)
    }
}

private extension ClipTracks.Picture {
    /// Live Photo movies store more than they show, and old formats have pixels that aren't square, so the visible part
    /// is scaled to the size the track declares.
    func upright(_ buffer: CVPixelBuffer) -> CIImage {
        let visible = CVImageBufferGetCleanRect(buffer)
        // Core Image's y axis points up, which reverses the direction of turns.
        let turn = CGAffineTransform(a: transform.a, b: -transform.b, c: -transform.c, d: transform.d, tx: 0, ty: 0)
        return CIImage(cvPixelBuffer: buffer)
            .cropped(to: visible)
            .transformed(by: CGAffineTransform(
                scaleX: naturalSize.width / visible.width, y: naturalSize.height / visible.height)
                .concatenating(turn))
    }
}
