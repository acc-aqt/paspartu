import AVFoundation
import SwiftUI

/// Shows what a player plays. The picture of the last player stays until a new one has its own, so nothing flashes.
struct PlayerView: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> PlayerLayerView {
        PlayerLayerView()
    }

    func updateNSView(_ view: PlayerLayerView, context: Context) {
        view.show(player)
    }
}

final class PlayerLayerView: NSView {
    private var current: AVPlayerLayer?
    private var readiness: NSKeyValueObservation?

    init() {
        super.init(frame: .zero)
        wantsLayer = true
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    /// The page below handles all clicks.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func show(_ player: AVPlayer) {
        guard current?.player !== player else { return }
        let next = AVPlayerLayer(player: player)
        next.videoGravity = .resize
        next.frame = bounds
        layer?.insertSublayer(next, at: 0)
        current = next
        readiness = next.observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak self] next, _ in
            guard next.isReadyForDisplay else { return }
            Task { @MainActor in self?.removeOldLayers() }
        }
    }

    private func removeOldLayers() {
        guard current?.isReadyForDisplay == true else { return }
        layer?.sublayers?.filter { $0 !== current }.forEach { $0.removeFromSuperlayer() }
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.sublayers?.forEach { $0.frame = bounds }
        CATransaction.commit()
    }
}
