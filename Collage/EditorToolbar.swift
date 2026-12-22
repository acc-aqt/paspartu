import CollageCore
import SwiftUI

struct EditorToolbar: ToolbarContent {
    let editor: Editor
    let window: WindowState

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            if window.runningImports > 0 {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityLabel("Adding photos")
            }
            Button("Rotate", systemImage: "rotate.right") { editor.rotateSelection(.clockwise) }
                .help("Turn the selected media 90° clockwise")
                .disabled(!editor.canRotateSelection)
            SafeAreasToggle()
            Button("Add Photos", systemImage: "photo.badge.plus") { window.isChoosingPhotos = true }
                .help("Add photos to the page")
            Button("Apple Photos", systemImage: "photo.on.rectangle.angled") { window.applePhotosTarget = .page }
                .help("Add photos from Apple Photos to the page")
            Button("Export", systemImage: "square.and.arrow.up") { window.isExporting = true }
                .help("Export the page as an image")
            SidePanelToggle()
        }
    }
}
