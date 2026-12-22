import AppKit
import SwiftUI

/// What can be done with the pointer and keyboard but has no button.
struct TipsCommands: Commands {
    var body: some Commands {
        CommandGroup(replacing: .help) {
            Button("Tips and Shortcuts") { NSWindow.tips.makeKeyAndOrderFront(nil) }
        }
    }
}

private extension NSWindow {
    /// Not a SwiftUI `Window`: with a second scene, SwiftUI opens the empty Settings window at launch.
    static let tips: NSWindow = {
        let window = NSWindow(contentViewController: NSHostingController(rootView: TipsList()))
        window.title = String(localized: "Tips and Shortcuts")
        window.styleMask = [.titled, .closable]
        window.appearance = NSAppearance(named: .darkAqua)
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.center()
        return window
    }()
}

private struct TipsList: View {
    var body: some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 20, verticalSpacing: 12) {
            tip("Crop", "Double-click a frame. Drag to move its media, and scroll or pinch to zoom. Press Esc to finish.")
            tip("Replace", "Drop a file on a frame. The frame keeps its position and size.")
            tip("Resize", "Drag a corner to keep the shape of the frame, or an edge to change one side.")
            tip("Turn snapping off", "Hold Command while you drag.")
            tip("Select several frames", "Shift-click them, or drag across them from an empty spot.")
            tip("Nudge", "Press an arrow key to move by 1 px, or with Shift by 10 px.")
            tip("Play or pause", "Press Space.")
        }
        .padding(20)
        .frame(width: 480)
    }

    private func tip(_ title: LocalizedStringKey, _ text: LocalizedStringKey) -> some View {
        GridRow {
            Text(title)
                .fontWeight(.semibold)
                .gridColumnAlignment(.trailing)
            Text(text)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
