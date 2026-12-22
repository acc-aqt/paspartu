import CollageCore
import SwiftUI

/// Trim and end behavior of the selected clip. Shows nothing unless exactly one clip is selected.
struct ClipControls: View {
    let editor: Editor

    var body: some View {
        if let frame = selectedFrame, let clip = frame.media?.clip {
            Divider()
            VStack(alignment: .leading, spacing: 12) {
                Text("Clip")
                    .font(.headline)
                TrimControls(editor: editor, frame: frame.id, clip: clip)
                Picker("At the End", selection: endBehavior(of: frame.id, clip)) {
                    Text("Loop").tag(EndBehavior.loop)
                    Text("Hold Last Frame").tag(EndBehavior.holdLastFrame)
                }
                .help("What the clip does when it is shorter than the project")
            }
            .padding()
            .id(frame.id)
        }
    }

    private var selectedFrame: Frame? {
        guard editor.selection.count == 1 else { return nil }
        return editor.project.frames.first { editor.selection.contains($0.id) }
    }

    private func endBehavior(of frame: Frame.ID, _ clip: Clip) -> Binding<EndBehavior> {
        Binding {
            clip.endBehavior
        } set: {
            editor.endGestures()
            editor.perform(.setEndBehavior(of: frame, $0))
        }
    }
}

private struct TrimControls: View {
    let editor: Editor
    let frame: Frame.ID
    let clip: Clip

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TrimBar(editor: editor, frame: frame, clip: clip)
            timeField("Start", .start, at: clip.trimStart)
            timeField("End", .end, at: clip.trimEnd)
            if !clip.canTrim {
                Text("This clip is too short to trim.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .disabled(!clip.canTrim)
        .onDisappear { editor.endTrimming() }
    }

    private func timeField(_ title: LocalizedStringKey, _ edge: TrimEdge, at seconds: TimeInterval) -> some View {
        SecondsField(title: title, seconds: seconds) { newSeconds in
            if editor.activeTrim != nil {
                editor.trim(to: newSeconds)
            } else {
                editor.endGestures()
                editor.perform(.trimClip(in: frame, edge, to: newSeconds))
            }
        } onStepping: { isStepping in
            if isStepping { editor.beginTrimming(edge, of: frame) } else { editor.endTrimming() }
        }
    }
}
