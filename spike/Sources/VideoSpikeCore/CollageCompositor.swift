import AVFoundation
import CoreImage
import CoreImage.CIFilterBuiltins

struct RenderLayer {
    enum Content {
        case photo(CIImage)
        case clip(trackID: CMPersistentTrackID, transform: CGAffineTransform)
    }

    let rect: CGRect
    let content: Content
}

final class CollageInstruction: NSObject, AVVideoCompositionInstructionProtocol, @unchecked Sendable {
    let timeRange: CMTimeRange
    let layers: [RenderLayer]
    let requiredSourceTrackIDs: [NSValue]?
    let enablePostProcessing = false
    let containsTweening = true
    let passthroughTrackID = kCMPersistentTrackID_Invalid

    init(timeRange: CMTimeRange, layers: [RenderLayer]) {
        self.timeRange = timeRange
        self.layers = layers
        self.requiredSourceTrackIDs = layers.compactMap { layer in
            guard case .clip(let trackID, _) = layer.content else { return nil }
            return NSNumber(value: trackID)
        }
    }
}

/// The one renderer. AVPlayer and AVAssetReader both create it from the same AVVideoComposition.
class CollageCompositor: NSObject, AVVideoCompositing, @unchecked Sendable {
    /// The curve AVFoundation uses to read BT.709 video. `CGColorSpace.itur_709` encodes with gamma 2.4 instead,
    /// which washes out everything on the page.
    private static let outputColorSpace = CGColorSpace(name: CGColorSpace.coreMedia709)!

    private let queue = DispatchQueue(label: "collage.compositor", qos: .userInteractive)
    private let context = CIContext(options: [.cacheIntermediates: false, .name: "collage"])
    private var renderSize = Collage.pageSize

    var supportsWideColorSourceFrames: Bool { false }
    var supportsHDRSourceFrames: Bool { false }
    var canConformColorOfSourceFrames: Bool { false }

    let sourcePixelBufferAttributes: [String: any Sendable]? = [
        kCVPixelBufferPixelFormatTypeKey as String: [
            kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange,
            kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
            kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
        ],
    ]
    let requiredPixelBufferAttributesForRenderContext: [String: any Sendable] = [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
    ]

    func renderContextChanged(_ newRenderContext: AVVideoCompositionRenderContext) {
        queue.sync { renderSize = newRenderContext.size }
    }

    func startRequest(_ request: AVAsynchronousVideoCompositionRequest) {
        let requestedAt = CACurrentMediaTime()
        queue.async { [self] in
            guard let instruction = request.videoCompositionInstruction as? CollageInstruction,
                  let output = request.renderContext.newPixelBuffer()
            else { return request.finish(with: SpikeError.exportFailed) }
            let missing = render(instruction.layers, of: request, into: output)
            request.finish(withComposedVideoFrame: output)
            RenderLog.shared.add(.init(
                compositionTime: request.compositionTime.seconds, requestedAt: requestedAt,
                finishedAt: CACurrentMediaTime(), missingSourceFrames: missing))
        }
    }

    /// Returns how many clips had no source frame.
    private func render(
        _ layers: [RenderLayer], of request: AVAsynchronousVideoCompositionRequest, into output: CVPixelBuffer
    ) -> Int {
        let page = CGRect(origin: .zero, size: Collage.pageSize)
        var image = CIImage(color: .white).cropped(to: page)
        var missing = 0
        for layer in layers {
            switch layer.content {
            case .photo(let photo):
                image = place(photo, in: layer.rect).composited(over: image)
            case .clip(let trackID, let transform):
                guard let source = request.sourceFrame(byTrackID: trackID) else {
                    missing += 1
                    continue
                }
                let upright = sdrImage(from: source)
                    .cropped(to: CVImageBufferGetCleanRect(source))
                    .oriented(orientation(of: transform))
                image = place(upright, in: layer.rect).composited(over: image)
            }
        }
        let scale = renderSize.width / page.width
        context.render(
            image.transformed(by: CGAffineTransform(scaleX: scale, y: scale)),
            to: output, bounds: CGRect(origin: .zero, size: renderSize), colorSpace: Self.outputColorSpace)
        return missing
    }

    func sdrImage(from source: CVPixelBuffer) -> CIImage {
        CIImage(cvPixelBuffer: source)
    }

    /// Scales the media to cover its frame, centered, and flips to Core Image's bottom-left origin.
    private func place(_ media: CIImage, in rect: CGRect) -> CIImage {
        let target = CGRect(x: rect.minX, y: Collage.pageSize.height - rect.maxY, width: rect.width, height: rect.height)
        let extent = media.extent
        let scale = max(target.width / extent.width, target.height / extent.height)
        let transform = CGAffineTransform(translationX: -extent.midX, y: -extent.midY)
            .concatenating(CGAffineTransform(scaleX: scale, y: scale))
            .concatenating(CGAffineTransform(translationX: target.midX, y: target.midY))
        return media.clampedToExtent().transformed(by: transform).cropped(to: target)
    }
}

final class HDRInputCompositor: CollageCompositor, @unchecked Sendable {
    override var supportsWideColorSourceFrames: Bool { true }
    override var supportsHDRSourceFrames: Bool { true }
    /// Without this, AVFoundation still converts every source to BT.709 first.
    override var canConformColorOfSourceFrames: Bool { true }

    override func sdrImage(from source: CVPixelBuffer) -> CIImage {
        let image = CIImage(cvPixelBuffer: source)
        guard CVImageBufferGetColorSpace(source)?.isHDR == true else { return image }
        let filter = CIFilter.toneMapHeadroom()
        filter.inputImage = image
        filter.targetHeadroom = 1
        return filter.outputImage ?? image
    }
}

private func CVImageBufferGetColorSpace(_ buffer: CVPixelBuffer) -> CGColorSpace? {
    CVImageBufferCreateColorSpaceFromAttachments(CVBufferCopyAttachments(buffer, .shouldPropagate) ?? [:] as CFDictionary)?
        .takeRetainedValue()
}

private extension CGColorSpace {
    var isHDR: Bool { CGColorSpaceUsesITUR_2100TF(self) }
}

private func orientation(of transform: CGAffineTransform) -> CGImagePropertyOrientation {
    switch (transform.a.rounded(), transform.b.rounded()) {
    case (0, 1): .right
    case (-1, 0): .down
    case (0, -1): .left
    default: .up
    }
}
