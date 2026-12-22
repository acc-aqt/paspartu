import AVFoundation

/// The clips of a project side by side in one composition, repeated until the project ends.
/// `@unchecked` because AVFoundation doesn't mark its immutable compositions as sendable.
struct ClipTracks: @unchecked Sendable {
    /// What the composition depends on. Moving frames, cropping, photos and sound settings leave it as it is.
    struct Key: Equatable {
        private let files: [Frame.ID: String]
        private let frameCount: Int

        init(_ project: Project) {
            files = project.frames.reduce(into: [:]) { files, frame in
                if let media = frame.media, media.clip != nil { files[frame.id] = media.file }
            }
            frameCount = project.frameCount
        }
    }

    /// Where the renderer finds a clip's picture and how to turn it upright.
    struct Picture: Sendable {
        let trackID: CMPersistentTrackID
        let naturalSize: CGSize
        let transform: CGAffineTransform
    }

    let key: Key
    let composition: AVComposition
    let pictures: [Frame.ID: Picture]
    private let soundTrackIDs: [Frame.ID: CMPersistentTrackID]

    static func load(_ project: Project, mediaStore: MediaStore, skipsUnreadable: Bool) async throws -> ClipTracks {
        let composition = AVMutableComposition()
        var pictures: [Frame.ID: Picture] = [:]
        var soundTrackIDs: [Frame.ID: CMPersistentTrackID] = [:]
        for frame in project.frames {
            guard let media = frame.media, media.clip != nil else { continue }
            let source: Source
            do {
                source = try await Source(ClipFile(url: mediaStore.url(for: media)))
            } catch {
                if skipsUnreadable { continue }
                throw ExportError.unreadableMedia(name: media.name)
            }
            let trackID = try composition.insertLooping(
                source.video, range: source.range, every: source.range, until: project.videoDuration)
            pictures[frame.id] = Picture(
                trackID: trackID, naturalSize: source.naturalSize, transform: source.transform)
            // A clip whose sound can't be used still plays, without sound.
            soundTrackIDs[frame.id] = source.sound.flatMap { sound in
                try? composition.insertLooping(
                    sound.track, range: sound.range, every: source.range, until: project.videoDuration)
            }
        }
        guard !pictures.isEmpty else { throw ImportError.unreadableFile }
        let copy: AVComposition = composition
        return ClipTracks(key: Key(project), composition: copy, pictures: pictures, soundTrackIDs: soundTrackIDs)
    }

    func audioMix(for project: Project) -> AVAudioMix {
        // Not changed after this function returns.
        let mix = AVMutableAudioMix()
        mix.inputParameters = project.frames.compactMap { frame in
            guard let trackID = soundTrackIDs[frame.id], let clip = frame.media?.clip else { return nil }
            let parameters = AVMutableAudioMixInputParameters()
            parameters.trackID = trackID
            parameters.setVolume(clip.isMuted ? 0 : 1, at: .zero)
            return parameters
        }
        return mix
    }
}

private struct Source {
    /// Keeps the tracks usable.
    let file: ClipFile
    let video: AVAssetTrack
    let range: CMTimeRange
    let naturalSize: CGSize
    let transform: CGAffineTransform
    let sound: (track: AVAssetTrack, range: CMTimeRange)?

    init(_ file: ClipFile) async throws {
        self.file = file
        video = try await file.videoTrack()
        (range, naturalSize, transform) = try await video.load(.timeRange, .naturalSize, .preferredTransform)
        sound = await Self.sound(of: file, during: range)
    }

    /// Clips can hold several versions of their sound, such as stereo and spatial. Only the enabled one is meant to play.
    private static func sound(of file: ClipFile, during range: CMTimeRange) async
        -> (track: AVAssetTrack, range: CMTimeRange)? {
        for track in (try? await file.asset.loadTracks(withMediaType: .audio)) ?? [] {
            guard let (isEnabled, isDecodable, timeRange) = try? await track.load(.isEnabled, .isDecodable, .timeRange),
                  isEnabled, isDecodable
            else { continue }
            let shared = timeRange.intersection(range)
            return shared.isEmpty ? nil : (track, shared)
        }
        return nil
    }
}

private extension AVMutableComposition {
    /// Repeats a track in rounds as long as `round`, so that looping needs no logic in the renderer. `range` is the
    /// part of the round that the track covers; sound can start later or end earlier than its picture.
    func insertLooping(
        _ source: AVAssetTrack, range: CMTimeRange, every round: CMTimeRange, until end: CMTime
    ) throws -> CMPersistentTrackID {
        guard let track = addMutableTrack(
            withMediaType: source.mediaType, preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw ExportError.renderingFailed }
        do {
            var roundStart = CMTime.zero
            while roundStart < end {
                let start = roundStart + (range.start - round.start)
                let length = min(range.duration, end - start)
                if length > .zero {
                    try track.insertTimeRange(CMTimeRange(start: range.start, duration: length), of: source, at: start)
                }
                roundStart = roundStart + round.duration
            }
        } catch {
            removeTrack(track)
            throw error
        }
        return track.trackID
    }
}
