import CollageCore
import SwiftUI

/// The panel beside the page. Page settings go above the layer list, which takes the height that is left. Settings of
/// the selected clip go below it, so that the list does not move under the pointer when they appear.
struct SidePanel: View {
    /// The view setting that shows the panel. It is not part of a project.
    static let visibilityKey = "showsSidePanel"

    private static let minimumWidth: CGFloat = 200

    let editor: Editor

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Without a width, its texts wrap at every word and force the window to be as high as the screen.
            PageControls(editor: editor)
                .frame(minWidth: Self.minimumWidth)
            Divider()
            LayerList(editor: editor)
            ClipSoundControls(editor: editor)
                .frame(minWidth: Self.minimumWidth)
        }
        .inspectorColumnWidth(min: Self.minimumWidth, ideal: 240, max: 360)
    }
}

extension View {
    func sidePanel(for editor: Editor) -> some View {
        modifier(SidePanelModifier(editor: editor))
    }
}

private struct SidePanelModifier: ViewModifier {
    let editor: Editor
    @AppStorage(SidePanel.visibilityKey) private var isShown = true

    func body(content: Content) -> some View {
        content.inspector(isPresented: $isShown) {
            SidePanel(editor: editor)
                .id(ObjectIdentifier(editor))
        }
    }
}

struct SidePanelToggle: View {
    @AppStorage(SidePanel.visibilityKey) private var isOn = true

    var body: some View {
        Toggle("Side Panel", systemImage: "sidebar.trailing", isOn: $isOn)
            .help("Show the page settings and the list of layers")
    }
}
