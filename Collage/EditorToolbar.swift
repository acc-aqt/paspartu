import SwiftUI

struct EditorToolbar: ToolbarContent {
    let window: WindowState

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            if window.runningImports > 0 {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityLabel("Adding photos")
            }
            SafeAreasToggle()
            Button("Add Photos", systemImage: "photo.badge.plus") { window.isChoosingPhotos = true }
                .help("Add photos to the empty frames")
            Button("Apple Photos", systemImage: "photo.on.rectangle.angled") { window.applePhotosTarget = .page }
                .help("Add photos from Apple Photos to the empty frames")
            Button("Export", systemImage: "square.and.arrow.up") { window.isExporting = true }
                .help("Export the page as an image")
            SidePanelToggle()
        }
    }
}
