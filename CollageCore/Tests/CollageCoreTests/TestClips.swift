import AVFoundation
import CoreImage
import Testing

/// The four quarters of an upright picture. Different colors reveal wrong rotations and mirroring.
struct Quarters {
    var topLeft: RGB
    var topRight: RGB
    var bottomLeft: RGB
    var bottomRight: RGB

    static let mixed = Quarters(topLeft: .red, topRight: .green, bottomLeft: .blue, bottomRight: .grey)

    static func plain(_ color: RGB) -> Quarters {
        Quarters(topLeft: color, topRight: color, bottomLeft: color, bottomRight: color)
    }
}

struct TestSound {
    var start = 0.0
    var seconds: Double
    var channels: AVAudioChannelCount = 1
    var frequency = 440.0
    /// 1 is the loudest a file can hold.
    var level = 0.25
}

struct TestClip {
    /// The picture during each part of the clip.
    var pictures: [Quarters] = [.plain(.red)]
    var secondsPerPicture = 1.0
    /// The sound can start earlier.
    var pictureStart = 0.0
    var size = CGSize(width: 320, height: 180)
    var codec = AVVideoCodecType.h264
    /// Clockwise turn that makes the stored picture upright, as cameras write it.
    var rotation = 0
    var isHLG = false
    var sound: TestSound?
    var contentIdentifier: String?
}

extension TestFolder {
    /// Frames are spaced irregularly between 24 and 30 fps, like iPhone clips.
    func clip(_ name: String, _ clip: TestClip = TestClip()) async throws -> URL {
        let file = url.appending(path: name)
        // The system's encoder can refuse work while other tests keep it busy.
        for _ in 0..<5 {
            if (try? await write(clip, to: file)) != nil { return file }
            try? FileManager.default.removeItem(at: file)
            try await Task.sleep(for: .milliseconds(200))
        }
        try await write(clip, to: file)
        return file
    }

    private func write(_ clip: TestClip, to file: URL) async throws {
        let writer = try AVAssetWriter(outputURL: file, fileType: file.pathExtension.lowercased() == "mp4" ? .mp4 : .mov)
        if let identifier = clip.contentIdentifier { writer.metadata = [contentIdentifierItem(identifier)] }
        let isTurned = clip.rotation % 180 != 0
        let stored = isTurned ? CGSize(width: clip.size.height, height: clip.size.width) : clip.size
        let video = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings(clip, stored: stored))
        video.transform = transform(rotation: clip.rotation, stored: stored)
        let pixelFormat = clip.isHLG ? kCVPixelFormatType_64RGBAHalf : kCVPixelFormatType_32BGRA
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: pixelFormat,
            kCVPixelBufferWidthKey as String: stored.width, kCVPixelBufferHeightKey as String: stored.height,
        ])
        writer.add(video)
        let audio = clip.sound.map { sound in
            AVAssetWriterInput(mediaType: .audio, outputSettings: sound.settings)
        }
        if let audio { writer.add(audio) }
        guard writer.startWriting() else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
        writer.startSession(atSourceTime: .zero)
        if let audio, let sound = clip.sound {
            guard audio.append(try sine(sound)) else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
            audio.markAsFinished()
        }

        let colorSpace = CGColorSpace(name: clip.isHLG ? CGColorSpace.itur_2100_HLG : CGColorSpace.coreMedia709)!
        let context = CIContext()
        let duration = Double(clip.pictures.count) * clip.secondsPerPicture
        let start = CMTime(seconds: clip.pictureStart, preferredTimescale: 600)
        var time = CMTime.zero
        var index = 0
        while time.seconds < duration {
            let picture = clip.pictures[Int(time.seconds / clip.secondsPerPicture)]
            let image = storedImage(picture, clip: clip)
            // Not from the adaptor's pool: it can disappear while it is used if the encoder gives up.
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(
                nil, Int(stored.width), Int(stored.height), pixelFormat,
                [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary] as CFDictionary, &buffer)
            guard let output = buffer else { throw CocoaError(.fileWriteUnknown) }
            context.render(image, to: output, bounds: CGRect(origin: .zero, size: stored), colorSpace: colorSpace)
            while !video.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(1)) }
            guard adaptor.append(output, withPresentationTime: start + time) else {
                throw writer.error ?? CocoaError(.fileWriteUnknown)
            }
            time = time + CMTime(value: index.isMultiple(of: 2) ? 20 : 25, timescale: 600)
            index += 1
        }
        video.markAsFinished()
        writer.endSession(atSourceTime: CMTime(seconds: max(clip.pictureStart + duration, clip.sound?.end ?? 0), preferredTimescale: 600))
        await writer.finishWriting()
        if let error = writer.error { throw error }
    }

    private func videoSettings(_ clip: TestClip, stored: CGSize) -> [String: Any] {
        var settings: [String: Any] = [
            AVVideoCodecKey: clip.codec, AVVideoWidthKey: stored.width, AVVideoHeightKey: stored.height,
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
            ],
        ]
        if clip.isHLG {
            settings[AVVideoColorPropertiesKey] = [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_2020,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_2100_HLG,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_2020,
            ]
            settings[AVVideoCompressionPropertiesKey] = [AVVideoProfileLevelKey: "HEVC_Main10_AutoLevel"]
        }
        return settings
    }

    private func transform(rotation: Int, stored: CGSize) -> CGAffineTransform {
        switch rotation {
        case 90: CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: stored.height, ty: 0)
        case 180: CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: stored.width, ty: stored.height)
        case 270: CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: stored.width)
        default: .identity
        }
    }

    /// Core Image has its origin at the bottom left.
    private func storedImage(_ picture: Quarters, clip: TestClip) -> CIImage {
        let (width, height) = (clip.size.width / 2, clip.size.height / 2)
        let quarters = [
            (picture.topLeft, 0, height), (picture.topRight, width, height),
            (picture.bottomLeft, 0, 0), (picture.bottomRight, width, 0),
        ]
        let upright = quarters.reduce(CIImage.empty()) { image, quarter in
            let (color, x, y) = quarter
            let components = [color.red, color.green, color.blue].map { Double($0) / 255 }
            let fill = clip.isHLG
                ? CIColor(red: components[0], green: components[1], blue: components[2],
                          colorSpace: CGColorSpace(name: CGColorSpace.itur_2100_HLG)!)!
                : CIColor(cgColor: color.cgColor)
            return CIImage(color: fill).cropped(to: CGRect(x: x, y: y, width: width, height: height))
                .composited(over: image)
        }
        let turnedBack: CGImagePropertyOrientation = switch clip.rotation {
        case 90: .left
        case 180: .down
        case 270: .right
        default: .up
        }
        return upright.oriented(turnedBack)
    }

    private func sine(_ sound: TestSound) throws -> CMSampleBuffer {
        let format = try #require(sound.layout.map {
            AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 48_000, interleaved: true, channelLayout: $0)
        } ?? AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 48_000, channels: sound.channels, interleaved: true))
        let count = Int(48_000 * sound.seconds)
        let samples = (0..<count).flatMap { index -> [Int16] in
            let value = 32_767 * sound.level * sin(Double(index) * 2 * .pi * sound.frequency / 48_000)
            return Array(repeating: Int16(value), count: Int(sound.channels))
        }
        let bytes = samples.count * 2
        var block: CMBlockBuffer?
        CMBlockBufferCreateWithMemoryBlock(
            allocator: nil, memoryBlock: nil, blockLength: bytes, blockAllocator: nil, customBlockSource: nil,
            offsetToData: 0, dataLength: bytes, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block)
        CMBlockBufferReplaceDataBytes(
            with: samples, blockBuffer: try #require(block), offsetIntoDestination: 0, dataLength: bytes)
        var sample: CMSampleBuffer?
        CMAudioSampleBufferCreateReadyWithPacketDescriptions(
            allocator: nil, dataBuffer: try #require(block), formatDescription: format.formatDescription,
            sampleCount: count, presentationTimeStamp: CMTime(seconds: sound.start, preferredTimescale: 48_000),
            packetDescriptions: nil, sampleBufferOut: &sample)
        return try #require(sample)
    }

    private func contentIdentifierItem(_ identifier: String) -> AVMetadataItem {
        let item = AVMutableMetadataItem()
        item.identifier = .quickTimeMetadataContentIdentifier
        item.dataType = kCMMetadataBaseDataType_UTF8 as String
        item.value = identifier as NSString
        return item
    }
}

private extension TestSound {
    var end: Double { start + seconds }

    /// Only needed for more than two channels.
    var layout: AVAudioChannelLayout? {
        channels > 2 ? AVAudioChannelLayout(layoutTag: kAudioChannelLayoutTag_Quadraphonic) : nil
    }

    var settings: [String: Any] {
        var settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: channels,
        ]
        if let layout {
            settings[AVChannelLayoutKey] = Data(bytes: layout.layout, count: MemoryLayout<AudioChannelLayout>.size)
        }
        return settings
    }
}
