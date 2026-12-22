import CollageCore
import SwiftUI

/// The panel beside the page. Settings go above the layer list, which takes the height that is left.
struct SidePanel: View {
    /// The view setting that shows the panel. It is not part of a project.
    static let visibilityKey = "showsSidePanel"

    let editor: Editor

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageControls(editor: editor)
            Divider()
            LayerList(editor: editor)
        }
        .inspectorColumnWidth(min: 200, ideal: 240, max: 360)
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
