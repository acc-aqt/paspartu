import AVFoundation
import UniformTypeIdentifiers

/// Reads clips upright, whatever orientation the file stores.
public struct ClipFile: Sendable {
    public static let supportedTypes: [UTType] = [.mpeg4Movie, .quickTimeMovie]

    /// Dolby Vision clips are HEVC with a code of their own.
    private static let supportedCodecs = ["avc1", "avc3", "hvc1", "hev1", "dvh1", "dvhe", "muxa"]

    let url: URL
    /// Tracks don't keep their asset alive, so this must exist for as long as they are used (ADR 0001).
    let asset: AVURLAsset

    init(url: URL) {
        self.url = url
        asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
    }

    static func isClip(_ url: URL) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return false }
        return supportedTypes.contains(type)
    }

    func validatedSizeAndClip() async throws -> (CGSize, Clip) {
        guard let track = try? await videoTrack(),
              let (descriptions, size, transform) = try? await track.load(
                .formatDescriptions, .naturalSize, .preferredTransform),
              let range = try? await pictureRange(of: track)
        else { throw ImportError.unreadableFile }
        guard descriptions.allSatisfy({ Self.supportedCodecs.contains($0.mediaSubType.description.unquoted) }) else {
            throw ImportError.unsupportedCodec
        }
        let upright = CGRect(origin: .zero, size: size).applying(transform)
        guard upright.width > 0, upright.height > 0, range.duration > .zero, await canDecode(at: range.start)
        else { throw ImportError.unreadableFile }
        return (
            CGSize(width: upright.width.rounded(), height: upright.height.rounded()),
            Clip(duration: range.duration.seconds, hasSound: await sound(during: range) != nil))
    }

    func videoTrack() async throws -> AVAssetTrack {
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw ImportError.unreadableFile
        }
        return track
    }

    /// From the first picture to the end. Clips cut without re-encoding can have sound before their first picture, and
    /// some encoders start the picture a few frames late. That time is left out, so that there is always a picture.
    func pictureRange(of track: AVAssetTrack) async throws -> CMTimeRange {
        let (whole, segments) = try await track.load(.timeRange, .segments)
        guard let first = segments.first(where: { !$0.isEmpty })?.timeMapping else { return whole }
        let firstPicture = track.makeSampleCursorAtFirstSampleInDecodeOrder()?.presentationTimeStamp ?? .zero
        let delay = max(firstPicture - first.source.start, .zero)
        return CMTimeRange(start: first.target.start + delay, end: whole.end)
    }

    /// Clips can hold several versions of their sound, such as stereo and spatial. Only the enabled one is meant to play.
    func sound(during range: CMTimeRange) async -> (track: AVAssetTrack, range: CMTimeRange)? {
        for track in (try? await asset.loadTracks(withMediaType: .audio)) ?? [] {
            guard let (isEnabled, isDecodable, timeRange) = try? await track.load(.isEnabled, .isDecodable, .timeRange),
                  isEnabled, isDecodable
            else { continue }
            let shared = timeRange.intersection(range)
            return shared.isEmpty ? nil : (track, shared)
        }
        return nil
    }

    private func canDecode(at time: CMTime) async -> Bool {
        let generator = AVAssetImageGenerator(asset: asset)
        generator.maximumSize = CGSize(width: 64, height: 64)
        return (try? await generator.image(at: time)) != nil
    }
}

private extension String {
    /// Four-character codes are described in quotes.
    var unquoted: String { trimmingCharacters(in: CharacterSet(charactersIn: "'")) }
}
