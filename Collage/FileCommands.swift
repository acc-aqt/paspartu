import SwiftUI

/// Never disabled, for the same reason as `DocumentCommands`.
struct FileCommands: Commands {
    let documents: OpenDocuments

    private var window: WindowState? { documents.current?.window }

    var body: some Commands {
        CommandGroup(replacing: .importExport) {
            Button("Add Photos…") { window?.isChoosingPhotos = true }
                .keyboardShortcut("i", modifiers: [.command, .shift])
            Button("Add from Apple Photos…") { window?.applePhotosTarget = .page }
                .keyboardShortcut("i", modifiers: [.command, .option])
            Button("Export…") { window?.isExporting = true }
                .keyboardShortcut("e")
        }
    }
}
