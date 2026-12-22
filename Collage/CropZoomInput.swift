import AppKit
import CollageCore
import SwiftUI

/// Zooms the cropped media by scrolling or pinching. SwiftUI does not report scrolling outside a scroll view.
struct CropZoomInput: NSViewRepresentable {
    let editor: Editor
    let placement: PagePlacement

    func makeNSView(context: Context) -> CropZoomView { CropZoomView() }

    func updateNSView(_ view: CropZoomView, context: Context) {
        view.editor = editor
        view.placement = placement
    }
}

/// Watches events instead of receiving them, so that it never covers the views around it.
final class CropZoomView: NSView {
    var editor: Editor?
    var placement: PagePlacement?
    private var monitor: Any?
    private var wheelEnd: Task<Void, Never>?

    private static let zoomPerPoint: CGFloat = 0.005
    private static let zoomPerWheelLine: CGFloat = 0.05
    /// A mouse wheel does not say when it stops.
    private static let wheelPause = Duration.milliseconds(300)

    override var isFlipped: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        guard window != nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .magnify]) { [weak self] event in
            guard let self, event.window === window, bounds.contains(location(of: event)) else { return event }
            handle(event)
            return nil
        }
    }

    private func location(of event: NSEvent) -> CGPoint {
        convert(event.locationInWindow, from: nil)
    }

    private func handle(_ event: NSEvent) {
        if event.type == .magnify {
            follow(event, as: .pinch, factor: 1 + event.magnification)
        } else if !event.momentumPhase.isEmpty {
            // Zooming stops when the fingers leave the trackpad.
        } else if event.phase.isEmpty {
            turnWheel(event)
        } else {
            wheelEnd?.cancel()
            wheelEnd = nil
            follow(event, as: .scroll, factor: exp(event.scrollingDeltaY * Self.zoomPerPoint))
        }
    }

    private func follow(_ event: NSEvent, as gesture: CropGesture, factor: CGFloat) {
        if event.phase.contains(.began) { editor?.beginCropGesture(gesture) }
        zoom(by: factor, at: event, during: gesture)
        if !event.phase.isDisjoint(with: [.ended, .cancelled]) { editor?.endCropGesture(gesture) }
    }

    private func turnWheel(_ event: NSEvent) {
        if wheelEnd == nil { editor?.beginCropGesture(.scroll) }
        let step = event.hasPreciseScrollingDeltas ? Self.zoomPerPoint : Self.zoomPerWheelLine
        zoom(by: exp(event.scrollingDeltaY * step), at: event, during: .scroll)
        wheelEnd?.cancel()
        wheelEnd = Task { [weak self] in
            try? await Task.sleep(for: Self.wheelPause)
            guard !Task.isCancelled else { return }
            self?.wheelEnd = nil
            self?.editor?.endCropGesture(.scroll)
        }
    }

    private func zoom(by factor: CGFloat, at event: NSEvent, during gesture: CropGesture) {
        guard let placement else { return }
        editor?.zoomMedia(by: factor, around: placement.pagePoint(location(of: event)), during: gesture)
    }
}
