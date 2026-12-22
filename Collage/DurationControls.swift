import CollageCore
import SwiftUI

/// How long the project lasts. Pages without clips have no duration.
struct DurationControls: View {
    let editor: Editor

    var body: some View {
        if editor.project.hasClips {
            VStack(alignment: .leading, spacing: 8) {
                SecondsField(title: "Duration", seconds: editor.project.duration, change: setDuration) { isStepping in
                    if isStepping {
                        editor.endGestures()
                        editor.beginStep()
                    } else {
                        editor.endStep()
                    }
                }
                Toggle("As long as the longest clip", isOn: isAutomatic)
            }
            .help("From 1 second to 10 minutes. Shorter clips loop or hold their last frame.")
        }
    }

    private var isAutomatic: Binding<Bool> {
        Binding {
            editor.project.durationOverride == nil
        } set: { isAutomatic in
            editor.endGestures()
            editor.perform(.setDuration(isAutomatic ? nil : editor.project.duration))
        }
    }

    private func setDuration(_ seconds: TimeInterval) {
        editor.perform(.setDuration(seconds))
    }
}
