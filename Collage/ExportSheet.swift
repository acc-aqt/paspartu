import AppKit
import CollageCore
import SwiftUI
import UniformTypeIdentifiers

struct ExportSheet: View {
    private enum Kind {
        case image
        case video
    }

    private struct RunningExport {
        let kind: Kind
        let progress: Progress
    }

    let editor: Editor
    let window: WindowState

    @Environment(\.dismiss) private var dismiss
    @State private var format = ImageFormat.jpg
    @State private var scale = ImageScale.x2
    @State private var running: RunningExport?
    @State private var failure: ExportFailure?

    private var kind: Kind {
        running?.kind ?? (editor.project.hasClips ? .video : .image)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            switch kind {
            case .image:
                Text("Export Image").font(.headline)
                ImageOptions(format: $format, scale: $scale)
                    .disabled(running != nil)
            case .video:
                Text("Export Video").font(.headline)
                VideoSummary(duration: editor.project.duration)
            }
            if let running {
                ProgressView(running.progress)
                    .labelsHidden()
                    .accessibilityLabel("Exporting…")
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { cancel() }
                    .keyboardShortcut(.cancelAction)
                Button("Export…") { chooseDestination() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(running != nil)
            }
        }
        .padding(20)
        .frame(width: 380)
        .exportFailureAlert($failure)
    }

    /// The first click stops the export, the next one closes the window.
    private func cancel() {
        if running != nil { window.exportTask?.cancel() } else { dismiss() }
    }

    private func chooseDestination() {
        let kind = kind
        let panel = NSSavePanel()
        panel.allowedContentTypes = [contentType(of: kind)]
        panel.nameFieldStringValue = String(localized: "Collage")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let progress = Progress()
        running = RunningExport(kind: kind, progress: progress)
        window.exportTask = Task {
            await export(kind, to: url, progress: progress)
            running = nil
        }
    }

    private func contentType(of kind: Kind) -> UTType {
        switch kind {
        case .image: format == .jpg ? .jpeg : .png
        case .video: .mpeg4Movie
        }
    }

    private func export(_ kind: Kind, to url: URL, progress: Progress) async {
        do {
            switch kind {
            case .image: try await editor.exportImage(format: format, scale: scale, to: url)
            case .video: try await editor.exportVideo(to: url, progress: progress)
            }
            dismiss()
        } catch is CancellationError {
            return
        } catch {
            failure = ExportFailure(isVideo: kind == .video, error: error)
        }
    }
}

private struct ImageOptions: View {
    @Binding var format: ImageFormat
    @Binding var scale: ImageScale

    var body: some View {
        Form {
            Picker("Format", selection: $format) {
                Text(verbatim: "JPG").tag(ImageFormat.jpg)
                Text(verbatim: "PNG").tag(ImageFormat.png)
            }
            Picker("Size", selection: $scale) {
                Text("1× (1080 × 1920)").tag(ImageScale.x1)
                Text("2× (2160 × 3840)").tag(ImageScale.x2)
            }
        }
        .pickerStyle(.segmented)
    }
}

private struct VideoSummary: View {
    let duration: TimeInterval

    var body: some View {
        Text("MP4, 1080 × 1920, \(Duration.seconds(duration), format: .time(pattern: .minuteSecond))")
            .foregroundStyle(.secondary)
    }
}
