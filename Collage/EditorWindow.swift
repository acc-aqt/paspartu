import CollageCore
import SwiftUI

/// What one window shows besides the project itself.
@Observable final class WindowState {
    var isChoosingFiles = false
    /// Where media picked in Apple Photos goes. The picker is open while this is set.
    var applePhotosTarget: ImportTarget?
    var transfers: [MediaTransfer] = []
    var isExporting = false
    var exportTask: Task<Void, Never>?
    private var imports: [UUID: Task<Void, Never>] = [:]
    var importFailures: [ImportFailure] = []
    var missingMediaCount = 0

    var isImporting: Bool { !imports.isEmpty }
    /// Downloads don't count, because they are listed below the page.
    var isImportingFiles: Bool { imports.count > transfers.count }

    /// Runs an import that returns what failed.
    func runImport(_ work: @escaping () async -> [ImportFailure]) {
        let id = UUID()
        imports[id] = Task {
            importFailures += await work()
            imports[id] = nil
        }
    }

    /// Nothing more is added to the project.
    func stopImports() {
        for task in imports.values { task.cancel() }
        imports = [:]
        transfers = []
    }
}

struct EditorWindow: View {
    let editor: Editor
    @Bindable var window: WindowState

    var body: some View {
        Workspace(
            editor: editor, window: window, importMedia: importMedia, receiveMedia: receiveMedia,
            chooseFromApplePhotos: { window.applePhotosTarget = $0 })
            .id(ObjectIdentifier(editor))
            .safeAreaInset(edge: .top, spacing: 0) { AlignmentBar(editor: editor) }
            .frame(minWidth: 420, minHeight: 520)
            .sidePanel(for: editor)
            .editCommands(for: editor)
            .arrangeCommands(for: editor)
            .toolbar { EditorToolbar(editor: editor, window: window) }
            .layoutPicker(for: editor)
            .mediaFileImport(window: window, importMedia: importMedia)
            .missingMediaAlert(window: window)
            .applePhotosPicker(target: $window.applePhotosTarget, receiveMedia: receiveMedia)
            .preferredColorScheme(.dark)
    }

    private func importMedia(_ urls: [URL], onto target: ImportTarget) {
        window.runImport { await editor.importMedia(from: urls, onto: target) }
    }

    private func receiveMedia(_ transfer: MediaTransfer, onto target: ImportTarget) {
        window.transfers.append(transfer)
        window.runImport {
            defer { window.transfers.removeAll { $0 === transfer } }
            return await editor.importMedia(from: transfer, onto: target)
        }
    }
}
