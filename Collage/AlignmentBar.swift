import CollageCore
import SwiftUI

/// Always visible above the page, so that the buttons are easy to find and stay in place.
struct AlignmentBar: View {
    let editor: Editor

    var body: some View {
        HStack(spacing: 14) {
            ControlGroup {
                alignButton("Align Left", "align.horizontal.left", .left)
                alignButton("Align Center", "align.horizontal.center", .center)
                alignButton("Align Right", "align.horizontal.right", .right)
            }
            ControlGroup {
                alignButton("Align Top", "align.vertical.top", .top)
                alignButton("Align Middle", "align.vertical.center", .middle)
                alignButton("Align Bottom", "align.vertical.bottom", .bottom)
            }
            ControlGroup {
                spaceButton("Space Equally Side by Side", "distribute.horizontal", .horizontally)
                spaceButton("Space Equally Top to Bottom", "distribute.vertical", .vertically)
            }
        }
        .labelStyle(.iconOnly)
        .fixedSize()
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(.bar)
    }

    private func alignButton(_ name: LocalizedStringKey, _ icon: String, _ alignment: FrameAlignment) -> some View {
        Button(name, systemImage: icon) { editor.alignSelection(alignment) }
            .disabled(editor.selection.isEmpty)
            .help(Text("\(Text(name)). A single frame lines up with the page margins or center."))
    }

    private func spaceButton(_ name: LocalizedStringKey, _ icon: String, _ direction: SpacingDirection) -> some View {
        Button(name, systemImage: icon) { editor.spaceSelection(direction) }
            .disabled(!editor.canSpaceSelection)
            .help(Text("\(Text(name)). Needs three or more selected frames. The outer ones stay."))
    }
}
