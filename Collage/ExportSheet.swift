import AppKit
import CollageCore
import SwiftUI
import UniformTypeIdentifiers

struct ExportSheet: View {
    let editor: Editor

    @Environment(\.dismiss) private var dismiss
    @State private var format = ImageFormat.jpg
    @State private var scale = ImageScale.x2
    @State private var isWriting = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Export Image")
                .font(.headline)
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
            if editor.project.hasClips {
                Text("Pages with clips can’t be exported yet.")
                    .foregroundStyle(.secondary)
            }
            HStack {
                if isWriting { ProgressView().controlSize(.small) }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Export…") { chooseDestination() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(editor.project.hasClips)
            }
        }
        .disabled(isWriting)
        .padding(20)
        .frame(width: 380)
        .alert("The image couldn’t be exported", isPresented: hasError) {
            Button("OK") {}
        } message: {
            Text(verbatim: errorMessage ?? "")
        }
    }

    private var hasError: Binding<Bool> {
        Binding { errorMessage != nil } set: { if !$0 { errorMessage = nil } }
    }

    private func chooseDestination() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [format == .jpg ? .jpeg : .png]
        panel.nameFieldStringValue = String(localized: "Collage")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task { await export(to: url) }
    }

    private func export(to url: URL) async {
        isWriting = true
        defer { isWriting = false }
        do {
            try await editor.exportImage(format: format, scale: scale, to: url)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
