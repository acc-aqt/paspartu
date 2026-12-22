import CollageCore
import SwiftUI

/// Shown in the export window before the export starts, and in part in the editor. The user can go on without another
/// click.
struct ExportWarnings: View {
    let warnings: [ExportWarning]

    var body: some View {
        if !warnings.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(warnings, id: \.self) { warning in
                    Label {
                        text(for: warning)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.yellow)
                            .accessibilityLabel("Warning")
                    }
                }
            }
        }
    }

    private func text(for warning: ExportWarning) -> Text {
        switch warning {
        case .emptyFrames(count: 1): Text("One frame is still empty. It will be left out.")
        case .emptyFrames(let count): Text("\(count) frames are still empty. They will be left out.")
        case .longerThanOneStory: Text("Longer than 60 seconds. Instagram may split the story.")
        }
    }
}
