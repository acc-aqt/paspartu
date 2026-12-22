import AVFoundation
import Observation

/// Plays a page with clips. All clips follow this one clock.
@MainActor @Observable public final class PagePlayer {
    /// Nil while the page has no clips. When clips are added or replaced, a new player takes over as soon as it is ready,
    /// at the same time and playing if the old one was.
    public private(set) var player: AVPlayer?
    public private(set) var isPlaying = false
    /// The playhead in seconds.
    public private(set) var time: TimeInterval = 0
    /// In seconds.
    public private(set) var duration: TimeInterval = 0

    @ObservationIgnored private var rendition: Rendition?
    @ObservationIgnored private var isScrubbing = false
    @ObservationIgnored private var nextSeek: TimeInterval?
    @ObservationIgnored private var isSeeking = false
    @ObservationIgnored private var observation: PlaybackObservation?

    public init() {}

    public func play() {
        guard let player, !isPlaying else { return }
        if time > lastFrameTime - 0.001 { seek(to: 0) }
        isPlaying = true
        if !isScrubbing { player.play() }
    }

    public func pause() {
        isPlaying = false
        player?.pause()
    }

    public func togglePlayback() {
        isPlaying ? pause() : play()
    }

    /// Playback rests while the user holds the playhead.
    public func startScrubbing() {
        isScrubbing = true
        player?.pause()
    }

    public func endScrubbing() {
        isScrubbing = false
        if isPlaying { player?.play() }
    }

    /// Shows the page at exactly this time. During a drag, newer times replace ones that haven't been shown yet.
    public func seek(to seconds: TimeInterval) {
        time = min(max(seconds, 0), duration)
        nextSeek = time
        guard !isSeeking else { return }
        isSeeking = true
        Task {
            while let next = nextSeek {
                nextSeek = nil
                await player?.seekExactly(to: frameTime(at: next))
            }
            isSeeking = false
        }
    }

    /// Returns when the page is ready to be shown.
    func show(_ new: Rendition) async {
        let current = rendition
        rendition = new
        duration = new.composition.duration.seconds
        if let item = player?.currentItem, current?.composition === new.composition {
            item.videoComposition = new.videoComposition
            if current?.audioMix != new.audioMix { item.audioMix = new.audioMix }
        } else {
            await replacePlayer(with: new)
        }
    }

    func clear() {
        observation?.stop()
        observation = nil
        player?.pause()
        player = nil
        rendition = nil
        isPlaying = false
        time = 0
        duration = 0
    }

    private func replacePlayer(with new: Rendition) async {
        let item = AVPlayerItem(asset: new.composition)
        item.videoComposition = new.videoComposition
        item.audioMix = new.audioMix
        let next = AVPlayer(playerItem: item)
        next.automaticallyWaitsToMinimizeStalling = false
        await item.waitUntilReady()
        await next.seekExactly(to: frameTime(at: time))
        // Playback starts without a pause this way.
        _ = await next.preroll(atRate: 1)
        player?.pause()
        player = next
        time = min(time, duration)
        observation?.stop()
        observation = PlaybackObservation(
            of: next, playheadMoved: { [weak self] in self?.playheadMoved(to: $0) },
            reachedEnd: { [weak self] in self?.reachedEnd() })
        if isPlaying && !isScrubbing { next.play() }
    }

    private var lastFrameTime: TimeInterval {
        max(duration - Project.videoFrameDuration.seconds, 0)
    }

    /// There is no picture at the very end, so the end shows the last frame.
    private func frameTime(at seconds: TimeInterval) -> CMTime {
        let frame = (min(seconds, lastFrameTime) * Double(Project.framesPerSecond) + 0.001).rounded(.down)
        return CMTime(value: CMTimeValue(frame), timescale: CMTimeScale(Project.framesPerSecond))
    }

    private func playheadMoved(to seconds: TimeInterval) {
        guard isPlaying, !isScrubbing, !isSeeking else { return }
        time = min(seconds, duration)
    }

    private func reachedEnd() {
        guard isPlaying else { return }
        isPlaying = false
        seek(to: duration)
    }
}

private extension AVPlayer {
    func seekExactly(to time: CMTime) async {
        _ = await seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
    }
}

private extension AVPlayerItem {
    func waitUntilReady() async {
        let (statuses, continuation) = AsyncStream.makeStream(of: Status.self)
        let observation = observe(\.status, options: [.initial, .new]) { item, _ in continuation.yield(item.status) }
        for await status in statuses where status != .unknown { break }
        observation.invalidate()
    }
}

@MainActor private final class PlaybackObservation {
    private let player: AVPlayer
    private var timeObserver: Any?
    private var endObserver: (any NSObjectProtocol)?

    init(
        of player: AVPlayer, playheadMoved: @escaping @MainActor (TimeInterval) -> Void,
        reachedEnd: @escaping @MainActor () -> Void
    ) {
        self.player = player
        timeObserver = player.addPeriodicTimeObserver(forInterval: Project.videoFrameDuration, queue: .main) { time in
            MainActor.assumeIsolated { playheadMoved(time.seconds) }
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification, object: player.currentItem, queue: .main
        ) { _ in
            MainActor.assumeIsolated { reachedEnd() }
        }
    }

    isolated deinit {
        stop()
    }

    func stop() {
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        timeObserver = nil
        endObserver = nil
    }
}
