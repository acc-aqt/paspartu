import AVFoundation

extension Editor {
    /// Exports the page as it is now as an MP4; later edits don't change it. Cancelling the task or a failure leaves
    /// nothing behind, and an existing file at `url` stays as it was until the new one is complete.
    public func exportVideo(
        to url: URL, progress: Progress = Progress(), temporaryRoot: URL = MediaStore.defaultTemporaryRoot
    ) async throws {
        let activity = ProcessInfo.processInfo.beginActivity(options: .userInitiated, reason: "Exporting a video")
        defer { ProcessInfo.processInfo.endActivity(activity) }
        do {
            // Better now than after minutes of work.
            try VideoExport.checkDestination(url)
            let rendition = try await makeRendition()
            try await VideoExport(rendition: rendition, progress: progress).write(to: url, temporaryRoot: temporaryRoot)
        } catch {
            // Stopping the reader and writer can cause other errors.
            try Task.checkCancellation()
            throw error.isDiskFull ? ExportError.diskFull : error
        }
    }
}

private extension Error {
    /// AVFoundation, Foundation and the system each have their own error for it, and can wrap one in another.
    var isDiskFull: Bool {
        switch self {
        case AVError.diskFull, CocoaError.fileWriteOutOfSpace, POSIXError.ENOSPC: true
        default: ((self as NSError).userInfo[NSUnderlyingErrorKey] as? any Error)?.isDiskFull ?? false
        }
    }
}

/// Writes a rendition as an MP4, whatever it contains.
struct VideoExport: Sendable {
    let rendition: Rendition
    let progress: Progress

    fileprivate static let unitsPerSecond = 1000.0

    static func checkDestination(_ url: URL) throws {
        let files = FileManager.default
        guard files.isWritableFile(atPath: url.deletingLastPathComponent().path),
              !files.fileExists(atPath: url.path) || files.isWritableFile(atPath: url.path)
        else { throw ExportError.destinationNotWritable }
    }

    @concurrent func write(to url: URL, temporaryRoot: URL) async throws {
        // The writer leaves other files next to the video for a while, so it gets a folder of its own (ADR 0001).
        let folder = temporaryRoot.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let lock = try FolderLock.creating(folder)
        defer { withExtendedLifetime(lock) { try? FileManager.default.removeItem(at: folder) } }
        let file = folder.appending(path: "video.mp4")
        // The last unit is for moving the finished file into place.
        progress.totalUnitCount = Int64((rendition.composition.duration.seconds * Self.unitsPerSecond).rounded()) + 1
        try await encode(to: file)
        try Task.checkCancellation()
        do {
            try SafeFile.copy(file, to: url)
        } catch {
            throw error.isDiskFull ? error : ExportError.destinationNotWritable
        }
        progress.completedUnitCount = progress.totalUnitCount
    }

    private func encode(to file: URL) async throws {
        let composition = try await rendition.composition.withSoundTrack(
            silence: file.deletingLastPathComponent().appending(path: "silence.caf"))
        let reader = try AVAssetReader(asset: composition)
        let writer = try AVAssetWriter(outputURL: file, fileType: .mp4)
        writer.shouldOptimizeForNetworkUse = true
        let tracks = [
            Track(from: videoOutput(of: composition), of: reader, to: videoInput(), of: writer, progress: progress),
            Track(from: soundOutput(of: composition), of: reader, to: soundInput(), of: writer),
        ]
        do {
            try reader.start()
            try writer.start()
            writer.startSession(atSourceTime: .zero)
            try await withThrowingTaskGroup { group in
                for track in tracks { group.addTask { try await track.copy() } }
                // Unlike `waitForAll`, this stops the other one as soon as one fails.
                while try await group.next() != nil {}
            }
        } catch {
            reader.cancelReading()
            writer.cancelWriting()
            throw error
        }
        writer.endSession(atSourceTime: rendition.composition.duration)
        await writer.finishWriting()
        if let error = writer.error { throw error }
    }

    private func videoOutput(of composition: AVComposition) -> AVAssetReaderOutput {
        let output = AVAssetReaderVideoCompositionOutput(
            videoTracks: composition.tracks(withMediaType: .video),
            videoSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        output.videoComposition = rendition.videoComposition
        output.alwaysCopiesSampleData = false
        return output
    }

    /// All sound mixed together.
    private func soundOutput(of composition: AVComposition) -> AVAssetReaderOutput {
        let output = AVAssetReaderAudioMixOutput(audioTracks: composition.tracks(withMediaType: .audio), audioSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 2,
            AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false,
        ])
        output.audioMix = rendition.audioMix
        return output
    }

    private func videoInput() -> AVAssetWriterInput {
        let size = rendition.videoComposition.renderSize
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(size.width), AVVideoHeightKey: Int(size.height),
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
            ],
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: 12_000_000,
                AVVideoExpectedSourceFrameRateKey: Project.framesPerSecond,
                AVVideoMaxKeyFrameIntervalKey: 2 * Project.framesPerSecond,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
            ],
        ])
        input.mediaTimeScale = CMTimeScale(Project.framesPerSecond)
        return input
    }

    private func soundInput() -> AVAssetWriterInput {
        AVAssetWriterInput(mediaType: .audio, outputSettings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 2,
            AVEncoderBitRateKey: 192_000,
        ])
    }
}

/// The picture or the sound on its way from the rendition to the file. `@unchecked` because only `copy` uses the two
/// ends, and it runs once.
private struct Track: @unchecked Sendable {
    private let source: AVAssetReaderOutput.Provider<CMReadySampleBuffer<CMSampleBuffer.DynamicContent>>
    private let destination: AVAssetWriterInput.SampleBufferReceiver
    private let writer: AVAssetWriter
    private let progress: Progress?

    /// Smooth enough for a progress bar, without keeping the main thread busy.
    private static let reportInterval = Duration.milliseconds(33)

    init(
        from output: AVAssetReaderOutput, of reader: AVAssetReader,
        to input: AVAssetWriterInput, of writer: AVAssetWriter, progress: Progress? = nil
    ) {
        self.writer = writer
        self.progress = progress
        source = reader.outputProvider(for: output)
        destination = writer.inputReceiver(for: input)
    }

    func copy() async throws {
        var lastReport = ContinuousClock.now
        while let sample = try await nextSample() {
            try await append(sample)
            if let progress, ContinuousClock.now - lastReport >= Self.reportInterval {
                lastReport = .now
                progress.completedUnitCount = Int64(sample.presentationTimeStamp.seconds * VideoExport.unitsPerSecond)
            }
        }
        destination.finish()
    }

    private func nextSample() async throws -> CMReadySampleBuffer<CMSampleBuffer.DynamicContent>? {
        do {
            return try await source.next()
        } catch let error as AVError
            where [.invalidSampleCursor, .decodeFailed, .fileFailedToParse, .contentIsUnavailable].contains(error.code) {
            throw ExportError.unreadableMedia(name: nil)
        }
    }

    /// The receiver's own waiting `append` would not notice that the task was cancelled, or that the other track failed.
    private func append(_ sample: CMReadySampleBuffer<CMSampleBuffer.DynamicContent>) async throws {
        try Task.checkCancellation()
        while try !destination.appendImmediately(sample) {
            guard writer.status == .writing else { throw writer.error ?? ExportError.renderingFailed }
            try await Task.sleep(for: .milliseconds(2))
        }
    }
}
