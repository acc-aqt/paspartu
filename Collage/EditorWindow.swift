import CollageCore
import SwiftUI

/// What one window shows besides the project itself.
@Observable final class WindowState {
    var isChoosingPhotos = false
    /// Where media picked in Apple Photos goes. The picker is open while this is set.
    var applePhotosTarget: ImportTarget?
    var transfers: [MediaTransfer] = []
    var isExporting = false
    var runningImports = 0
    var importFailures: [ImportFailure] = []
    var missingMediaCount = 0
}

struct EditorWindow: View {
    let editor: Editor
    @Bindable var window: WindowState

    var body: some View {
        Workspace(
            editor: editor, importMedia: importMedia, receiveMedia: receiveMedia,
            chooseFromApplePhotos: { window.applePhotosTarget = $0 })
            .id(ObjectIdentifier(editor))
            .safeAreaInset(edge: .top, spacing: 0) { AlignmentBar(editor: editor) }
            .frame(minWidth: 420, minHeight: 520)
            .sidePanel(for: editor)
            .editCommands(for: editor)
            .arrangeCommands(for: editor)
            .toolbar { EditorToolbar(editor: editor, window: window) }
            .layoutPicker(for: editor)
            .photoImport(window: window, importMedia: importMedia)
            .missingMediaAlert(window: window)
            .applePhotosPicker(target: $window.applePhotosTarget, receiveMedia: receiveMedia)
            .overlay(alignment: .bottom) { TransferList(transfers: window.transfers) }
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

    private func receiveMedia(_ transfer: MediaTransfer, onto target: ImportTarget) {
        window.transfers.append(transfer)
        Task {
            let failures = await editor.importMedia(from: transfer, onto: target)
            window.importFailures += failures
            window.transfers.removeAll { $0 === transfer }
        }
    }
}
