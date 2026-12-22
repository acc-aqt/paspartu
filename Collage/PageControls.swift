import AppKit
import CollageCore
import SwiftUI

/// Margin, gap, background, duration and Tidy for the whole page.
struct PageControls: View {
    let editor: Editor

    var body: some View {
        let canTidy = editor.project.canTidy
        VStack(alignment: .leading, spacing: 12) {
            SpacingSlider(title: "Margin", spacing: .margin, editor: editor)
            SpacingSlider(title: "Gap", spacing: .gap, editor: editor)
            BackgroundPicker(editor: editor)
            DurationControls(editor: editor)
            Button("Tidy", systemImage: "rectangle.3.group") {
                editor.endGestures()
                editor.perform(.tidy)
            }
            .disabled(!canTidy)
            .help("Make margins, gaps and edges even, and keep the proportions of the frames")
            // Always takes its space, so that the layer list does not jump while frames are dragged.
            Text("Frames move with Tidy, Margin and Gap only when they form rows of one or two.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .opacity(canTidy ? 0 : 1)
                .accessibilityHidden(canTidy)
        }
        .padding()
    }
}

private struct SpacingSlider: View {
    let title: LocalizedStringKey
    let spacing: PageSpacing
    let editor: Editor

    @State private var isDragging = false

    var body: some View {
        let value = editor.project.value(of: spacing)
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title)
                Spacer()
                Text("\(Int(value)) px")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .accessibilityHidden(true)
            Slider(value: Binding { value } set: { change(to: $0) }, in: spacing.range) {
                Text(title)
            } onEditingChanged: { isEditing in
                isDragging = isEditing
                if isEditing { editor.beginDrag(spacing) } else { editor.endDrag() }
            }
            .labelsHidden()
            .accessibilityValue(Text("\(Int(value)) px"))
        }
    }

    /// The keyboard and VoiceOver change the value without a drag.
    private func change(to value: CGFloat) {
        if isDragging {
            editor.drag(spacingTo: value)
        } else {
            editor.endGestures()
            editor.perform(.setSpacing(spacing, to: value))
        }
    }
}

private struct BackgroundPicker: View {
    let editor: Editor

    var body: some View {
        ColorPicker("Background", selection: color, supportsOpacity: false)
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { notification in
                if notification.object is NSColorPanel { editor.endBackgroundChange() }
            }
    }

    private var color: Binding<CGColor> {
        Binding {
            editor.project.background.cgColor
        } set: {
            if let color = PageColor($0) { editor.changeBackground(to: color) }
        }
    }
}
