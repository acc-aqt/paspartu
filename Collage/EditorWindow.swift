import CollageCore
import SwiftUI

/// What one window shows besides the project itself.
@Observable final class WindowState {
    var isChoosingPhotos = false
    var isExporting = false
    var runningImports = 0
    var importFailures: [ImportFailure] = []
}

struct EditorWindow: View {
    @State private var editor = Editor()
    @State private var window = WindowState()

    var body: some View {
        Workspace(editor: editor, importMedia: importMedia)
            .frame(minWidth: 420, minHeight: 520)
            .editCommands(for: editor)
            .toolbar { EditorToolbar(window: window) }
            .photoImport(window: window, importMedia: importMedia)
            .sheet(isPresented: $window.isExporting) { ExportSheet(editor: editor) }
            .focusedSceneValue(window)
            .preferredColorScheme(.dark)
    }

    private func importMedia(_ urls: [URL], onto target: ImportTarget) {
        Task {
            window.runningImports += 1
            let failures = await editor.importMedia(from: urls, onto: target)
            window.importFailures += failures
            window.runningImports -= 1
        }
    }
}
