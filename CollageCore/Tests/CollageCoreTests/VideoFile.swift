import AVFoundation
import Testing

/// Reads an exported video the way another app would.
struct VideoFile {
    let url: URL
    private let asset: AVURLAsset

    init(_ url: URL) {
        self.url = url
        asset = AVURLAsset(url: url)
    }

    struct Properties: Equatable {
        var size: CGSize
        var codec: String
        var framesPerSecond: Double
        var seconds: Double
        var primaries: String?
        var curve: String?
        var matrix: String?
        var audioCodecs: [String]
    }

    func properties() async throws -> Properties {
        let video = try #require(try await asset.loadTracks(withMediaType: .video).first)
        let (size, rate, formats) = try await video.load(.naturalSize, .nominalFrameRate, .formatDescriptions)
        let format = try #require(formats.first)
        func color(_ key: CMFormatDescription.Extensions.Key) -> String? {
            format.extensions[key]?.propertyListRepresentation as? String
        }
        let audio = try await asset.loadTracks(withMediaType: .audio)
        var audioCodecs: [String] = []
        for track in audio {
            audioCodecs += try await track.load(.formatDescriptions).map { $0.mediaSubType.description }
        }
        return Properties(
            size: size, codec: format.mediaSubType.description, framesPerSecond: Double(rate),
            seconds: try await asset.load(.duration).seconds, primaries: color(.colorPrimaries),
            curve: color(.transferFunction), matrix: color(.yCbCrMatrix), audioCodecs: audioCodecs)
    }

    /// The start time of every frame, in 1/30 s.
    func frameTimes() async throws -> [Double] {
        let reader = try AVAssetReader(asset: asset)
        let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        ])
        reader.add(output)
        try #require(reader.startReading())
        var times: [Double] = []
        while let sample = output.copyNextSampleBuffer() {
            if sample.numSamples > 0 { times.append(sample.presentationTimeStamp.seconds * 30) }
        }
        return times.sorted()
    }

    /// The names of the file's top-level parts. Players can start before the download ends if `moov` precedes `mdat`.
    func parts() throws -> [String] {
        let data = try Data(contentsOf: url, options: .alwaysMapped)
        var names: [String] = []
        var offset = 0
        while offset + 16 <= data.count {
            func number(at start: Int, bytes: Int) -> Int {
                data[start..<start + bytes].reduce(0) { $0 << 8 | Int($1) }
            }
            names.append(String(decoding: data[offset + 4..<offset + 8], as: UTF8.self))
            let size = number(at: offset, bytes: 4)
            offset += size == 1 ? number(at: offset + 8, bytes: 8) : max(size, 8)
        }
        return names
    }

    func page(at seconds: Double) async throws -> Pixels {
        let generator = AVAssetImageGenerator(asset: asset)
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        return try Pixels(try await generator.image(at: CMTime(seconds: seconds, preferredTimescale: 600)).image)
    }

    /// The color at a point in every frame. Unlike an image generator, which can return the frame before, this is exact.
    func colors(x: Int, y: Int) async throws -> [RGB] {
        let reader = try AVAssetReader(asset: asset)
        let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            // Small pictures are much faster to compare.
            kCVPixelBufferWidthKey as String: 108, kCVPixelBufferHeightKey as String: 192,
        ])
        reader.add(output)
        try #require(reader.startReading())
        var colors: [RGB] = []
        while let sample = output.copyNextSampleBuffer() {
            if let picture = sample.imageBuffer { colors.append(try Pixels(picture)[x / 10, y / 10]) }
        }
        return colors
    }

    /// Mono samples from -1 to 1 at 48 kHz.
    func sound() async throws -> [Float] {
        let reader = try AVAssetReader(asset: asset)
        let track = try #require(try await asset.loadTracks(withMediaType: .audio).first)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false,
        ])
        reader.add(output)
        try #require(reader.startReading())
        var samples: [Float] = []
        while let sample = output.copyNextSampleBuffer() {
            guard let block = sample.dataBuffer else { continue }
            samples += try block.dataBytes().withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        }
        return samples
    }

    /// When the sound starts for the last time, in seconds.
    func lastSoundStart() async throws -> Double {
        let samples = try await sound()
        // Between two beeps there is at least a tenth of a second of silence.
        let silence = 4_800
        var lastLoud = -silence
        var start = 0
        for (index, sample) in samples.enumerated() where abs(sample) > 0.05 {
            if index - lastLoud >= silence { start = index }
            lastLoud = index
        }
        return Double(start) / 48_000
    }

    /// The first frame of the last run of frames with this color at a point, looking only at the last seconds.
    func lastStart(of color: RGB, x: Int, y: Int, inLast seconds: Double) async throws -> Int {
        let reader = try AVAssetReader(asset: asset)
        let end = try await asset.load(.duration)
        reader.timeRange = CMTimeRange(start: end - CMTime(seconds: seconds, preferredTimescale: 30), end: end)
        let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        ])
        reader.add(output)
        try #require(reader.startReading())
        var start: Int?
        var wasShown = true
        while let sample = output.copyNextSampleBuffer() {
            guard let picture = sample.imageBuffer else { continue }
            let isShown = try Pixels(picture)[x, y].isClose(to: color, tolerance: 25)
            if isShown, !wasShown { start = Int((sample.presentationTimeStamp.seconds * 30).rounded()) }
            wasShown = isShown
        }
        return try #require(start)
    }
}
