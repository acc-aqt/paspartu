import CollageCore
import SwiftUI

/// Mute and volume of the selected clip. Shows nothing unless exactly one clip is selected.
struct ClipSoundControls: View {
    let editor: Editor

    var body: some View {
        if let (id, clip) = selectedClip {
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Text("Sound")
                    .font(.headline)
                if clip.hasSound {
                    MuteToggle(id: id, clip: clip, editor: editor)
                    VolumeSlider(id: id, clip: clip, editor: editor)
                        .id(id)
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

    private var selectedClip: (Frame.ID, Clip)? {
        guard editor.selection.count == 1,
              let frame = editor.project.frames.first(where: { editor.selection.contains($0.id) }),
              let clip = frame.media?.clip
        else { return nil }
        return (frame.id, clip)
    }
}

private struct MuteToggle: View {
    let id: Frame.ID
    let clip: Clip
    let editor: Editor

    var body: some View {
        Toggle("Mute", isOn: Binding { clip.isMuted } set: { isMuted in
            editor.endGestures()
            editor.perform(.setMuted(id, isMuted))
        })
    }
}

private struct VolumeSlider: View {
    let id: Frame.ID
    let clip: Clip
    let editor: Editor

    @State private var isDragging = false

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
            Slider(value: Binding { clip.volume } set: { change(to: $0) }, in: 0...1) {
                Text("Volume")
            } onEditingChanged: { isEditing in
                isEditing ? beginDrag() : endDrag()
            }
            .labelsHidden()
            .accessibilityValue(Text(clip.volume, format: .percent))
            .help("Clips that are too loud together are all played more quietly, so that they don’t distort")
        }
        // The clip can be deleted or deselected with the keyboard during a drag.
        .onDisappear(perform: endDrag)
    }

    private func beginDrag() {
        isDragging = true
        editor.endGestures()
        editor.beginStep()
    }

    private func endDrag() {
        guard isDragging else { return }
        isDragging = false
        editor.endStep()
    }

    /// The keyboard and VoiceOver change the value without a drag.
    private func change(to volume: Double) {
        if !isDragging { editor.endGestures() }
        editor.perform(.setVolume(id, volume))
    }
}
