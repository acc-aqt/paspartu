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

    /// Measured with three iPhone clips: shorter drops more frames during a drag, longer shows edits later.
    private static let replacementInterval = Duration.milliseconds(150)

    @ObservationIgnored private var rendition: Rendition?
    /// What the player item was last given.
    @ObservationIgnored private var playedRendition: Rendition?
    @ObservationIgnored private var lastReplacement = ContinuousClock.now
    @ObservationIgnored private var isRedrawPlanned = false
    @ObservationIgnored private var isScrubbing = false
    @ObservationIgnored private var nextSeek: TimeInterval?
    @ObservationIgnored private var isSeeking = false
    @ObservationIgnored private var observation: PlaybackObservation?

    public init() {}

    public func play() {
        guard let player, !isPlaying else { return }
        if let rendition, rendition.videoFrameTime(at: time) >= rendition.videoFrameTime(at: duration) { seek(to: 0) }
        isPlaying = true
        if !isScrubbing { player.play() }
    }

    public func pause() {
        player?.pause()
        // The playhead can be a few frames behind the picture while the interface is busy.
        if let player, isPlaying, !isScrubbing, !isSeeking { seek(to: player.currentTime().seconds) }
        isPlaying = false
        redraw()
    }

    public func togglePlayback() {
        isPlaying ? pause() : play()
    }

    /// Playback rests while the user holds the playhead.
    public func startScrubbing() {
        isScrubbing = true
        player?.pause()
        redraw()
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
            while let next = nextSeek, let player, let rendition {
                nextSeek = nil
                await player.seekExactly(to: rendition.videoFrameTime(at: next))
            }
            isSeeking = false
        }
    }

    /// Returns when the page is ready to be shown.
    func show(_ new: Rendition) async {
        if let rendition, rendition.composition === new.composition {
            if rendition.audioMix !== new.audioMix { player?.currentItem?.audioMix = new.audioMix }
            self.rendition = new
            redraw()
        } else {
            let next = await preparePlayer(for: new)
            takeOver(next, showing: new)
        }
    }

    func clear() {
        observation?.stop()
        observation = nil
        player?.pause()
        player = nil
        rendition = nil
        playedRendition = nil
        isPlaying = false
        time = 0
        duration = 0
    }

    /// A new video composition makes the player draw again at once. A playing player would stop showing pictures if it
    /// got new ones all the time, so during a drag they are spaced out, and the frames in between draw the newest state.
    private func redraw() {
        guard let rendition, rendition.videoComposition !== playedRendition?.videoComposition else { return }
        let sinceLast = ContinuousClock.now - lastReplacement
        if isPlaying, !isScrubbing, sinceLast < Self.replacementInterval {
            playedRendition?.draw(rendition)
            redrawLater(after: Self.replacementInterval - sinceLast)
        } else {
            player?.currentItem?.videoComposition = rendition.videoComposition
            playedRendition = rendition
            lastReplacement = .now
        }
    }

    private func redrawLater(after delay: Duration) {
        guard !isRedrawPlanned else { return }
        isRedrawPlanned = true
        Task {
            try? await Task.sleep(for: delay)
            isRedrawPlanned = false
            redraw()
        }
    }

    /// The old player stays in use until the new one has its picture and sound ready at the playhead.
    private func preparePlayer(for new: Rendition) async -> AVPlayer {
        let item = AVPlayerItem(asset: new.composition)
        item.videoComposition = new.videoComposition
        item.audioMix = new.audioMix
        let next = AVPlayer(playerItem: item)
        next.automaticallyWaitsToMinimizeStalling = false
        await item.waitUntilReady()
        guard item.status == .readyToPlay, next.status == .readyToPlay else { return next }
        // The playhead can move meanwhile. During playback it never stands still, so don't chase it forever.
        var prepared: CMTime?
        for _ in 0..<3 where prepared != new.videoFrameTime(at: time) {
            let target = new.videoFrameTime(at: time)
            await next.seekExactly(to: target)
            _ = await next.preroll(atRate: 1)
            prepared = target
        }
        return next
    }

    private func takeOver(_ next: AVPlayer, showing new: Rendition) {
        player?.pause()
        observation?.stop()
        player = next
        rendition = new
        playedRendition = new
        duration = new.composition.duration.seconds
        time = min(time, duration)
        observation = PlaybackObservation(
            of: next, playheadMoved: { [weak self] in self?.playheadMoved(to: $0) },
            reachedEnd: { [weak self] in self?.reachedEnd() })
        if isPlaying && !isScrubbing {
            next.play()
        } else if next.currentTime() != new.videoFrameTime(at: time) {
            seek(to: time)
        }
    }

    private func playheadMoved(to seconds: TimeInterval) {
        guard isPlaying, !isScrubbing, !isSeeking else { return }
        time = min(seconds, duration)
    }

    private func reachedEnd() {
        guard isPlaying else { return }
        isPlaying = false
        redraw()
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
