import AppKit
import SwiftUI

/// The standard document menu items. SwiftUI only adds them for its own document scenes. They are never disabled,
/// because SwiftUI may refresh that only when the menu opens, and a shortcut would then find Save still disabled.
struct DocumentCommands: Commands {
    let documents: OpenDocuments

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New") { documents.newDocument(nil) }
                .keyboardShortcut("n")
            Button("Open…") { documents.openDocument(nil) }
                .keyboardShortcut("o")
            OpenRecentMenu(documents: documents)
        }
        CommandGroup(replacing: .saveItem) {
            Button("Close") { NSApp.sendAction(#selector(NSWindow.performClose), to: nil, from: nil) }
                .keyboardShortcut("w")
            Button("Save…") { documents.current?.save(nil) }
                .keyboardShortcut("s")
            Button("Duplicate") { documents.current?.duplicate(nil) }
                .keyboardShortcut("s", modifiers: [.command, .shift])
            Button("Rename…") { documents.current?.rename(nil) }
            Button("Move To…") { documents.current?.move(nil) }
        }
    }
}

private struct OpenRecentMenu: View {
    let documents: OpenDocuments

    var body: some View {
        Menu("Open Recent") {
            ForEach(documents.recent, id: \.self) { url in
                Button(FileManager.default.displayName(atPath: url.path)) { documents.open(url) }
            }
            Divider()
            Button("Clear Menu") { documents.clearRecentDocuments(nil) }
                .disabled(documents.recent.isEmpty)
        }
    }
}
