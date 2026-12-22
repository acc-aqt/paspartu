import AppKit
import CollageCore
import SwiftUI

struct FinishedExport {
    let kind: ExportKind
    let file: URL
}

struct FinishedExportView: View {
    let export: FinishedExport
    let close: () -> Void

    var body: some View {
        switch export.kind {
        case .image: Text("Image exported").font(.headline)
        case .video: Text("Video exported").font(.headline)
        }
        Text(verbatim: export.file.lastPathComponent)
            .lineLimit(1)
            .truncationMode(.middle)
            .foregroundStyle(.secondary)
        HStack {
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([export.file]) }
            ShareButton(file: export.file)
            Spacer()
            Button("Done", action: close)
                .keyboardShortcut(.defaultAction)
                .background {
                    // One button can't have both Return and Escape.
                    Button("Done", action: close)
                        .keyboardShortcut(.cancelAction)
                        .opacity(0)
                        .accessibilityHidden(true)
                }
        }
    }
}

/// Opens the system share sheet with a saved file.
private struct ShareButton: View {
    let file: URL

    @State private var anchor = NSView()
    @State private var picker: NSSharingServicePicker?

    var body: some View {
        Button("Share…") {
            let picker = NSSharingServicePicker(items: [file])
            self.picker = picker
            picker.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .minY)
        }
        .background(ShareAnchor(view: anchor))
    }
}

private struct ShareAnchor: NSViewRepresentable {
    let view: NSView

    func makeNSView(context: Context) -> NSView { view }
    func updateNSView(_ view: NSView, context: Context) {}
}
