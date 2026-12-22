import AVFoundation
import CoreImage
import ImageIO
import UniformTypeIdentifiers

struct RGB: Equatable {
    var red: Int
    var green: Int
    var blue: Int

    func isClose(to other: RGB, tolerance: Int = 12) -> Bool {
        abs(red - other.red) <= tolerance && abs(green - other.green) <= tolerance && abs(blue - other.blue) <= tolerance
    }

    static let red = RGB(red: 200, green: 30, blue: 30)
    static let green = RGB(red: 30, green: 160, blue: 30)
    static let blue = RGB(red: 30, green: 30, blue: 200)
    static let yellow = RGB(red: 200, green: 200, blue: 30)
    static let white = RGB(red: 255, green: 255, blue: 255)
}

/// Landscape pixels plus a 90° transform, like an iPhone portrait clip. Once upright, `top` is above `bottom`.
func writePortraitClip(to url: URL, seconds: [(top: RGB, bottom: RGB)], hlg: Bool = false, withAudio: Bool = false) async throws {
    let stored = CGSize(width: 640, height: 360)
    let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
    var settings: [String: Any] = [AVVideoCodecKey: AVVideoCodecType.hevc, AVVideoWidthKey: 640, AVVideoHeightKey: 360]
    if hlg {
        settings[AVVideoColorPropertiesKey] = [
            AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_2020,
            AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_2100_HLG,
            AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_2020,
        ]
        settings[AVVideoCompressionPropertiesKey] = [AVVideoProfileLevelKey: "HEVC_Main10_AutoLevel"]
    } else {
        settings[AVVideoColorPropertiesKey] = [
            AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
            AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
            AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
        ]
    }
    let video = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
    video.transform = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: stored.height, ty: 0)
    let format = hlg ? kCVPixelFormatType_64RGBAHalf : kCVPixelFormatType_32BGRA
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(
        assetWriterInput: video,
        sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: format,
            kCVPixelBufferWidthKey as String: 640, kCVPixelBufferHeightKey as String: 360,
        ])
    writer.add(video)

    let audio = AVAssetWriterInput(mediaType: .audio, outputSettings: [
        AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 1,
    ])
    if withAudio { writer.add(audio) }
    writer.startWriting()
    writer.startSession(atSourceTime: .zero)
    if withAudio {
        audio.append(sineSamples(seconds: seconds.count))
        audio.markAsFinished()
    }

    let colorSpace = CGColorSpace(name: hlg ? CGColorSpace.itur_2100_HLG : CGColorSpace.itur_709)!
    let context = CIContext()
    // Irregular 24/30 fps spacing, so tests cover variable frame rate.
    var time = CMTime.zero
    var index = 0
    while time.seconds < Double(seconds.count) {
        let colors = seconds[Int(time.seconds)]
        // Rotating 90° clockwise turns the stored left half into the upright top half.
        let left = solid(colors.top, colorSpace).cropped(to: CGRect(x: 0, y: 0, width: 320, height: 360))
        let right = solid(colors.bottom, colorSpace).cropped(to: CGRect(x: 320, y: 0, width: 320, height: 360))
        var buffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &buffer)
        context.render(left.composited(over: right), to: buffer!, bounds: CGRect(origin: .zero, size: stored), colorSpace: colorSpace)
        while !video.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(2)) }
        adaptor.append(buffer!, withPresentationTime: time)
        time = time + CMTime(value: index.isMultiple(of: 2) ? 20 : 25, timescale: 600)
        index += 1
    }
    video.markAsFinished()
    writer.endSession(atSourceTime: CMTime(value: CMTimeValue(seconds.count), timescale: 1))
    await writer.finishWriting()
    if let error = writer.error { throw error }
}

private func solid(_ color: RGB, _ space: CGColorSpace) -> CIImage {
    CIImage(color: CIColor(
        red: Double(color.red) / 255, green: Double(color.green) / 255, blue: Double(color.blue) / 255, colorSpace: space)!)
}

private func sineSamples(seconds: Int) -> CMSampleBuffer {
    let format = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 48_000, channels: 1, interleaved: true)!
    let count = 48_000 * seconds
    let samples = (0..<count).map { Int16(8_000 * sin(Double($0) * 2 * .pi * 440 / 48_000)) }
    var block: CMBlockBuffer?
    let bytes = count * 2
    CMBlockBufferCreateWithMemoryBlock(
        allocator: nil, memoryBlock: nil, blockLength: bytes, blockAllocator: nil, customBlockSource: nil,
        offsetToData: 0, dataLength: bytes, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block)
    CMBlockBufferReplaceDataBytes(with: samples, blockBuffer: block!, offsetIntoDestination: 0, dataLength: bytes)
    var sample: CMSampleBuffer?
    CMAudioSampleBufferCreateReadyWithPacketDescriptions(
        allocator: nil, dataBuffer: block!, formatDescription: format.formatDescription, sampleCount: count,
        presentationTimeStamp: .zero, packetDescriptions: nil, sampleBufferOut: &sample)
    return sample!
}

func writePhoto(to url: URL, color: RGB) throws {
    let context = CGContext(
        data: nil, width: 800, height: 600, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setFillColor(red: Double(color.red) / 255, green: Double(color.green) / 255, blue: Double(color.blue) / 255, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: 800, height: 600))
    let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, context.makeImage()!, nil)
    CGImageDestinationFinalize(destination)
}

/// Colors are read back in the 709 values stored in the file.
func pixel(in url: URL, at seconds: Double, x: Int, y: Int) async throws -> RGB {
    let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
    generator.requestedTimeToleranceBefore = .zero
    generator.requestedTimeToleranceAfter = .zero
    let image = try await generator.image(at: CMTime(seconds: seconds, preferredTimescale: 600)).image
    var bytes = [UInt8](repeating: 0, count: 4)
    let context = CGContext(
        data: &bytes, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
        space: CGColorSpace(name: CGColorSpace.coreMedia709)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.draw(image, in: CGRect(x: -x, y: y - image.height + 1, width: image.width, height: image.height))
    return RGB(red: Int(bytes[0]), green: Int(bytes[1]), blue: Int(bytes[2]))
}
