import AVFoundation

extension AVComposition {
    /// With a silent track if no clip has sound, because some players and services expect every video to have sound.
    /// AVFoundation can't read a track without any media, so this writes a file with silence.
    func withSoundTrack(silence file: URL) async throws -> AVComposition {
        guard tracks(withMediaType: .audio).isEmpty else { return self }
        try Self.writeSilence(to: file, seconds: duration.seconds)
        let asset = AVURLAsset(url: file)
        guard let silence = try await asset.loadTracks(withMediaType: .audio).first,
              let copy = mutableCopy() as? AVMutableComposition,
              let track = copy.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw ExportError.renderingFailed }
        try track.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: silence, at: .zero)
        return copy
    }

    private static func writeSilence(to url: URL, seconds: Double) throws {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1),
              let second = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 48_000)
        else { throw ExportError.renderingFailed }
        // A new buffer is not guaranteed to be empty.
        second.floatChannelData?[0].update(repeating: 0, count: 48_000)
        second.frameLength = second.frameCapacity
        let file = try AVAudioFile(forWriting: url, settings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
        ])
        for _ in 0..<Int(seconds.rounded(.up)) { try file.write(from: second) }
    }
}
