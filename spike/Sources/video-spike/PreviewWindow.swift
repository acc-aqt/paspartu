import AppKit
import AVFoundation
import VideoSpikeCore

/// An AVPlayerLayer in a plain window, plus a video output that records which frames were ready at each screen refresh.
@MainActor
final class PreviewWindow: NSObject {
    private let rendition: Rendition
    private let window: NSWindow
    private let player: AVPlayer
    private let item: AVPlayerItem
    private let playerLayer: AVPlayerLayer
    private let frameProbe = AVPlayerItemVideoOutput(pixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
    ])
    private var refreshes = 0
    private var visibleRefreshes = 0
    private var shownFrames: [(frame: Int, late: Double)] = []
    private var hostMinusItemTime: Double?

    init(rendition: Rendition) {
        self.rendition = rendition
        item = AVPlayerItem(asset: rendition.composition)
        item.videoComposition = rendition.videoComposition
        player = AVPlayer(playerItem: item)
        player.actionAtItemEnd = .pause
        playerLayer = AVPlayerLayer(player: player)
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 495, height: 880), styleMask: [.titled, .closable],
            backing: .buffered, defer: false)
        super.init()
        let view = NSView(frame: window.contentLayoutRect)
        view.wantsLayer = true
        playerLayer.frame = view.bounds
        view.layer?.addSublayer(playerLayer)
        window.contentView = view
        window.title = "Video spike"
    }

    func show() {
        window.center()
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    func playAndMeasure() async throws {
        while item.status != .readyToPlay {
            if let error = item.error { throw error }
            try await Task.sleep(for: .milliseconds(20))
        }
        _ = await player.preroll(atRate: 1)
        item.add(frameProbe)
        let link = window.contentView!.displayLink(target: self, selector: #selector(refresh))
        link.add(to: .main, forMode: .common)
        let cpuStart = cpuSeconds()
        let start = CACurrentMediaTime()
        player.play()
        let end = rendition.duration.seconds
        while item.currentTime().seconds < end - 0.001, CACurrentMediaTime() - start < end + 10 {
            try await Task.sleep(for: .milliseconds(50))
        }
        let wall = CACurrentMediaTime() - start
        link.invalidate()
        report(wall: wall, cpu: cpuSeconds() - cpuStart)
    }

    @objc private func refresh(_ link: CADisplayLink) {
        let itemTime = frameProbe.itemTime(forHostTime: link.targetTimestamp)
        guard player.rate > 0, itemTime.isValid, itemTime >= .zero else { return }
        refreshes += 1
        if window.occlusionState.contains(.visible) { visibleRefreshes += 1 }
        hostMinusItemTime = link.targetTimestamp - itemTime.seconds
        guard frameProbe.hasNewPixelBuffer(forItemTime: itemTime) else { return }
        var frameTime = CMTime.invalid
        guard frameProbe.copyPixelBuffer(forItemTime: itemTime, itemTimeForDisplay: &frameTime) != nil else { return }
        shownFrames.append((Int((frameTime.seconds * 30).rounded()), itemTime.seconds - frameTime.seconds))
    }

    private func report(wall: Double, cpu: Double) {
        let log = RenderLog.shared.takeAll()
        let shown = Set(shownFrames.map(\.frame))
        let rendered = Set(log.map { Int(($0.compositionTime * 30).rounded()) })
        let renderTimes = log.map { ($0.finishedAt - $0.requestedAt) * 1000 }.sorted()
        let lateRenders = log.filter { entry in
            guard let offset = hostMinusItemTime else { return false }
            return entry.finishedAt > entry.compositionTime + offset
        }
        func percentile(_ p: Double) -> String {
            renderTimes.isEmpty ? "-" : format(renderTimes[Int(Double(renderTimes.count - 1) * p)])
        }
        print("screen refreshes: \(refreshes), window visible during \(visibleRefreshes)")
        print("expected frames: \(rendition.frameCount), rendered: \(rendered.count), ready on screen refresh: \(shown.count)")
        print("not ready: \(Set(0..<rendition.frameCount).subtracting(shown).sorted().prefix(40))")
        print("rendered after their display time: \(lateRenders.count), missing source frames: \(log.map(\.missingSourceFrames).reduce(0, +))")
        print("request to finished ms: median \(percentile(0.5)), p95 \(percentile(0.95)), p99 \(percentile(0.99)), max \(percentile(1))")
        print("shown later than due, max ms: \(format((shownFrames.map(\.late).max() ?? 0) * 1000))")
        print("played \(format(rendition.duration.seconds)) s in \(format(wall)) s, process CPU \(format(cpu / wall * 100)) % of one core")
    }

    /// Read from the player item, not from AVPlayerLayer: the layer keeps its old picture while the window is hidden.
    func previewFrame(at seconds: Double) async throws -> CVPixelBuffer {
        player.pause()
        let time = CMTime(value: CMTimeValue((seconds * 30).rounded()), timescale: 30)
        _ = await player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
        try await Task.sleep(for: .milliseconds(500))
        var frameTime = CMTime.invalid
        guard let buffer = frameProbe.copyPixelBuffer(forItemTime: time, itemTimeForDisplay: &frameTime),
              frameTime == time
        else { throw SpikeError.exportFailed }
        return buffer
    }

    private func cpuSeconds() -> Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        return Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec)
            + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1e6
    }
}
