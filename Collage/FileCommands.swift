import SwiftUI

struct FileCommands: Commands {
    let documents: OpenDocuments

    private var window: WindowState? { documents.current?.window }

    var body: some Commands {
        CommandGroup(replacing: .importExport) {
            Button("Add Photos…") { window?.isChoosingPhotos = true }
                .keyboardShortcut("i", modifiers: [.command, .shift])
                .disabled(window == nil)
            Button("Add from Apple Photos…") { window?.applePhotosTarget = .page }
                .keyboardShortcut("i", modifiers: [.command, .option])
                .disabled(window == nil)
            Button("Export…") { window?.isExporting = true }
                .keyboardShortcut("e")
                .disabled(window == nil)
        }
    }
}
