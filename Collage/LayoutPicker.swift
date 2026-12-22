import CollageCore
import SwiftUI

/// SwiftUI has a type with the same name.
private typealias Layout = CollageCore.Layout

extension View {
    /// The toolbar button for layouts, and the question before one removes media.
    func layoutPicker(for editor: Editor) -> some View {
        modifier(LayoutPicker(editor: editor))
    }
}

private struct LayoutPicker: ViewModifier {
    let editor: Editor

    @State private var isOpen = false
    /// Waits for the user to agree that media is removed.
    @State private var pendingLayout: Layout?

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Layout", systemImage: "rectangle.grid.1x2") { isOpen.toggle() }
                        .help("Choose a layout. Choosing the current one again makes its frames equal.")
                        .popover(isPresented: $isOpen, arrowEdge: .bottom) {
                            LayoutGrid(current: editor.project.layout, pick: pick)
                        }
                }
            }
            .alert(
                "Remove media from the page?", isPresented: isAsking, presenting: pendingLayout,
                actions: { layout in
                    Button("Remove", role: .destructive) {
                        editor.endGestures()
                        editor.perform(.applyLayout(layout))
                    }
                    Button("Cancel", role: .cancel) {}
                },
                message: { layout in
                    let count = editor.project.mediaLost(by: layout).count
                    if count == 1 {
                        Text("This layout has fewer frames. The last photo or clip on the page will be removed.")
                    } else {
                        Text("This layout has fewer frames. The last \(count) photos or clips on the page will be removed.")
                    }
                })
    }

    private var isAsking: Binding<Bool> {
        Binding { pendingLayout != nil } set: { if !$0 { pendingLayout = nil } }
    }

    /// The popover stays open, so that layouts can be compared quickly.
    private func pick(_ layout: Layout) {
        editor.endGestures()
        if editor.project.mediaLost(by: layout).isEmpty {
            editor.perform(.applyLayout(layout))
        } else {
            isOpen = false
            pendingLayout = layout
        }
    }
}

private struct LayoutGrid: View {
    let current: Layout
    let pick: (Layout) -> Void

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(52), spacing: 8), count: 3), spacing: 8) {
            ForEach(Layout.allCases, id: \.self) { layout in
                Button { pick(layout) } label: {
                    LayoutDrawing(layout: layout)
                        .padding(8)
                        .background(
                            layout == current ? Color.accentColor : .clear, in: .rect(cornerRadius: 8))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(layout.name)
                .accessibilityLabel(layout.name)
                .accessibilityAddTraits(layout == current ? .isSelected : [])
            }
        }
        .padding(12)
    }
}

/// A small page with the layout's frames. Its margin and gap are wider than the real ones, to stay visible.
private struct LayoutDrawing: View {
    let layout: Layout

    private static let pageSize = CGSize(width: 36, height: 64)

    var body: some View {
        Path { path in
            path.addRects(layout.frameRects(pageSize: Self.pageSize, margin: 3, gap: 2))
        }
        .fill(Color(white: 0.45))
        .frame(width: Self.pageSize.width, height: Self.pageSize.height)
        .background(.white, in: .rect(cornerRadius: 2))
    }
}

private extension Layout {
    var name: LocalizedStringKey {
        switch self {
        case .stackOf2: "Stack of 2"
        case .stackOf3: "Stack of 3"
        case .stackOf4: "Stack of 4"
        case .grid2x2: "2×2 grid"
        case .wideAboveTwo: "One wide frame above two"
        case .twoAboveWide: "Two frames above a wide one"
        }
    }
}
