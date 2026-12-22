import CollageCore
import SwiftUI

/// The context menu of every frame.
struct FrameMenus: View {
    let editor: Editor
    let window: WindowState
    let placement: PagePlacement

    var body: some View {
        ForEach(editor.project.frames) { frame in
            let rect = placement.viewRect(frame.rect)
            Color.clear
                .contentShape(Rectangle())
                .contextMenu {
                    if frame.media != nil {
                        Button("Crop") { editor.beginCropping(frame.id) }
                    }
                    Button(frame.media == nil ? "Add from Apple Photos…" : "Replace from Apple Photos…") {
                        window.applePhotosTarget = .frame(frame.id)
                    }
                }
                .frame(width: rect.width, height: rect.height)
                .offset(x: rect.minX, y: rect.minY)
        }
    }
}
