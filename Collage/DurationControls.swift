import CollageCore
import SwiftUI

/// How long the project lasts. Pages without clips have no duration.
struct DurationControls: View {
    let editor: Editor

    /// The undo step of a press on the arrows. Typing a time has none.
    @State private var steppingStep: EditStep?

    var body: some View {
        if editor.project.hasClips {
            VStack(alignment: .leading, spacing: 8) {
                SecondsField(title: "Duration", seconds: editor.project.duration, change: setDuration) { isStepping in
                    if isStepping { steppingStep = editor.beginStep() } else { endStepping() }
                }
                Toggle("As long as the longest clip", isOn: isAutomatic)
            }
            // The last clip can be deleted with the keyboard while an arrow is pressed.
            .onDisappear(perform: endStepping)
            .help("From 1 second to 10 minutes. Shorter clips loop or hold their last frame.")
        }
    }

    private var isAutomatic: Binding<Bool> {
        Binding {
            editor.project.durationOverride == nil
        } set: { isAutomatic in
            editor.perform(.setDuration(isAutomatic ? nil : editor.project.duration))
        }
    }

    private func setDuration(_ seconds: TimeInterval) {
        editor.perform(.setDuration(seconds), in: steppingStep)
    }

    private func endStepping() {
        if let steppingStep { editor.endStep(steppingStep) }
        steppingStep = nil
    }
}
