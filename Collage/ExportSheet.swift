import AppKit
import CollageCore
import SwiftUI
import UniformTypeIdentifiers

struct ExportSheet: View {
    let editor: Editor
    let window: WindowState
    let playback: PagePlayer

    @Environment(\.dismiss) private var dismiss
    @AppStorage("imageExportFormat") private var format = ImageFormat.jpg
    @AppStorage("imageExportScale") private var scale = ImageScale.x2
    /// What to export from a page with clips. Not remembered, because it is almost always the video.
    @State private var choice = ExportKind.video
    @State private var progress: Progress?
    @State private var failure: ExportFailure?
    @State private var finished: FinishedExport?

    private var kind: ExportKind { editor.project.hasClips ? choice : .image }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if let finished {
                FinishedExportView(export: finished) { dismiss() }
            } else if editor.project.hasMedia {
                options
                if let progress {
                    ProgressView(progress)
                        .labelsHidden()
                        .accessibilityLabel("Exporting…")
                } else {
                    ExportWarnings(warnings: editor.project.exportWarnings(for: kind))
                }
                buttons
            } else {
                Text("There is nothing to export yet").font(.headline)
                Text("Add a photo or clip to the page first.")
                buttons
            }
        }
        .padding(20)
        .frame(width: 380)
        .exportFailureAlert($failure)
        // The exported frame must be the one that stays visible behind this window.
        .onAppear { playback.pause() }
    }

    private var options: some View {
        Group {
            switch kind {
            case .image: Text("Export Image").font(.headline)
            case .video: Text("Export Video").font(.headline)
            }
            Form {
                if editor.project.hasClips {
                    Picker("Export", selection: $choice) {
                        Text("Video").tag(ExportKind.video)
                        Text("Current Frame").tag(ExportKind.image)
                    }
                }
                switch kind {
                case .image: ImageOptions(format: $format, scale: $scale)
                case .video: VideoSummary(duration: editor.project.duration)
                }
            }
            .pickerStyle(.segmented)
            .disabled(progress != nil)
        }
    }

    private var buttons: some View {
        HStack {
            Spacer()
            Button("Cancel", role: .cancel) { cancel() }
                .keyboardShortcut(.cancelAction)
            Button("Export…") { chooseDestination() }
                .keyboardShortcut(.defaultAction)
                .disabled(progress != nil || !editor.project.hasMedia)
        }
    }

    /// The first click stops the export, the next one closes the window.
    private func cancel() {
        if progress != nil { window.exportTask?.cancel() } else { dismiss() }
    }

    private func chooseDestination() {
        let kind = kind
        let panel = NSSavePanel()
        panel.allowedContentTypes = [contentType(of: kind)]
        panel.nameFieldStringValue = String(localized: "Collage")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let progress = Progress()
        self.progress = progress
        window.exportTask = Task {
            await export(kind, to: url, progress: progress)
            self.progress = nil
        }
    }

    private func contentType(of kind: ExportKind) -> UTType {
        switch kind {
        case .image: format == .jpg ? .jpeg : .png
        case .video: .mpeg4Movie
        }
    }

    private func export(_ kind: ExportKind, to url: URL, progress: Progress) async {
        do {
            switch kind {
            case .image: try await editor.exportImage(format: format, scale: scale, at: playback.time, to: url)
            case .video: try await editor.exportVideo(to: url, progress: progress)
            }
            finished = FinishedExport(kind: kind, file: url)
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
        Picker("Format", selection: $format) {
            Text(verbatim: "JPG").tag(ImageFormat.jpg)
            Text(verbatim: "PNG").tag(ImageFormat.png)
        }
        Picker("Size", selection: $scale) {
            Text("1× (1080 × 1920)").tag(ImageScale.x1)
            Text("2× (2160 × 3840)").tag(ImageScale.x2)
        }
    }
}

private struct VideoSummary: View {
    let duration: TimeInterval

    var body: some View {
        Text("MP4, 1080 × 1920, \(Duration.seconds(duration), format: .time(pattern: .minuteSecond))")
            .foregroundStyle(.secondary)
    }
}
