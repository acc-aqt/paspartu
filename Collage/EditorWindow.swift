import CollageCore
import SwiftUI

/// What one window shows besides the project itself.
@Observable final class WindowState {
    var isChoosingPhotos = false
    var isExporting = false
    var runningImports = 0
    var importFailures: [ImportFailure] = []
    var missingMediaCount = 0
}

struct EditorWindow: View {
    let editor: Editor
    @Bindable var window: WindowState

    var body: some View {
        Workspace(editor: editor, importMedia: importMedia)
            .id(ObjectIdentifier(editor))
            .frame(minWidth: 420, minHeight: 520)
            .toolbar { EditorToolbar(window: window) }
            .photoImport(window: window, importMedia: importMedia)
            .missingMediaAlert(window: window)
            .sheet(isPresented: $window.isExporting) { ExportSheet(editor: editor) }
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
