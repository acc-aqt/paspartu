import CollageCore
import SwiftUI

/// Mute and volume of the selected clip. Shows nothing unless exactly one clip is selected.
struct ClipSoundControls: View {
    let editor: Editor

    var body: some View {
        if let frame = editor.singleSelectedFrame, let clip = frame.media?.clip {
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Text("Sound")
                    .font(.headline)
                if clip.hasSound {
                    MuteToggle(id: frame.id, clip: clip, editor: editor)
                    VolumeSlider(id: frame.id, clip: clip, editor: editor)
                        .id(frame.id)
                        .disabled(clip.isMuted)
                } else {
                    Label("This clip has no sound.", systemImage: "speaker.slash")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
    }
}

private struct MuteToggle: View {
    let id: Frame.ID
    let clip: Clip
    let editor: Editor

    var body: some View {
        Toggle("Mute", isOn: Binding { clip.isMuted } set: { isMuted in
            editor.perform(.setMuted(id, isMuted))
        })
    }
}

private struct VolumeSlider: View {
    let id: Frame.ID
    let clip: Clip
    let editor: Editor

    /// The undo step of the drag. The keyboard and VoiceOver change the value without one.
    @State private var dragStep: EditStep?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text("Volume")
                Spacer()
                Text(clip.volume, format: .percent)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .accessibilityHidden(true)
            Slider(value: volume, in: 0...1) {
                Text("Volume")
            } onEditingChanged: { isEditing in
                if isEditing { dragStep = editor.beginStep() } else { endDrag() }
            }
            .labelsHidden()
            .accessibilityValue(Text(clip.volume, format: .percent))
            .help("Clips that are too loud together are all played more quietly, so that they don’t distort")
        }
        // The clip can be deleted or deselected with the keyboard during a drag.
        .onDisappear(perform: endDrag)
    }

    private var volume: Binding<Double> {
        Binding { clip.volume } set: { editor.perform(.setVolume(id, $0), in: dragStep) }
    }

    private func endDrag() {
        if let dragStep { editor.endStep(dragStep) }
        dragStep = nil
    }
}
