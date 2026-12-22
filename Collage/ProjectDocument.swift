import AppKit
import CollageCore
import SwiftUI
import Synchronization

/// Connects one project to the Mac's document system: its file, autosave, window title and Open Recent.
@objc(ProjectDocument) final class ProjectDocument: NSDocument {
    private struct Contents {
        var project: Project
        var mediaStore: MediaStore
    }

    let window = WindowState()
    private(set) var editor: Editor
    /// What the next save writes. Saving runs in the background, where the editor can't be read.
    nonisolated private let contents: Mutex<Contents>

    override init() {
        let editor = Editor()
        self.editor = editor
        contents = Mutex(Contents(project: editor.project, mediaStore: editor.mediaStore))
        super.init()
        // The editor's own undo history replaces the document's undo manager.
        hasUndoManager = false
        use(editor)
    }

    private func use(_ editor: Editor) {
        self.editor = editor
        contents.withLock { $0 = Contents(project: editor.project, mediaStore: editor.mediaStore) }
        editor.projectDidChange = { [weak self] project in
            self?.contents.withLock { $0.project = project }
            self?.updateChangeCount(.changeDone)
        }
        for controller in windowControllers {
            let content = controller.contentViewController as? NSHostingController<EditorWindow>
            content?.rootView = EditorWindow(editor: editor, window: window)
        }
    }

    // MARK: - Window

    override func makeWindowControllers() {
        let content = NSHostingController(rootView: EditorWindow(editor: editor, window: self.window))
        content.sceneBridgingOptions = [.toolbars]
        content.sizingOptions = [.minSize]
        let window = NSWindow(contentViewController: content)
        window.setContentSize(NSSize(width: 960, height: 960))
        window.center()
        addWindowController(NSWindowController(window: window))
    }

    /// Asks first if media is still being added. Then AppKit asks about unsaved changes as usual.
    override func canClose(
        withDelegate delegate: Any, shouldClose shouldCloseSelector: Selector?, contextInfo: UnsafeMutableRawPointer?
    ) {
        guard window.isImporting, let sheetParent = windowForSheet else {
            return super.canClose(withDelegate: delegate, shouldClose: shouldCloseSelector, contextInfo: contextInfo)
        }
        StopImportAlert.forClosing().beginSheetModal(for: sheetParent) { [self] response in
            if response == .alertFirstButtonReturn {
                StopImportAlert.refuse(
                    self, delegate: delegate, selector: shouldCloseSelector, contextInfo: contextInfo)
            } else {
                window.stopImports()
                canClose(withDelegate: delegate, shouldClose: shouldCloseSelector, contextInfo: contextInfo)
            }
        }
    }

    /// The export window blocks closing and quitting, but AppKit also closes a project whose file was deleted.
    override func close() {
        window.exportTask?.cancel()
        window.stopImports()
        super.close()
    }

    // MARK: - Reading

    nonisolated override func read(from url: URL, ofType typeName: String) throws {
        // AppKit reads on the main thread unless `canConcurrentlyReadDocuments` says otherwise.
        try MainActor.assumeIsolated {
            // The empty project this document started with must not count as a user of the package.
            if windowControllers.isEmpty { use(Editor()) }
            let opened = try ProjectPackage.open(url)
            use(Editor(project: opened.project, mediaStore: opened.mediaStore))
            window.missingMediaCount = opened.missingMediaCount
        }
    }

    // MARK: - Writing

    nonisolated override class var autosavesInPlace: Bool { true }

    /// Keeping old versions would need a complete copy of the package for each of them.
    nonisolated override class var preservesVersions: Bool { false }

    override func canAsynchronouslyWrite(
        to url: URL, ofType typeName: String, for saveOperation: NSDocument.SaveOperationType
    ) -> Bool {
        true
    }

    /// The document's own package is updated in place, so unchanged clips are never written again. In any other place
    /// AppKit writes a complete package to a temporary location first and then swaps it in.
    nonisolated override func writeSafely(
        to url: URL, ofType typeName: String, for saveOperation: NSDocument.SaveOperationType
    ) throws {
        guard isOwnPackage(url, for: saveOperation) else {
            return try super.writeSafely(to: url, ofType: typeName, for: saveOperation)
        }
        try write(to: url, ofType: typeName)
    }

    nonisolated override func write(to url: URL, ofType typeName: String) throws {
        let contents = contents.withLock { $0 }
        unblockUserInteraction()
        try ProjectPackage.save(contents.project, mediaStore: contents.mediaStore, to: url)
    }

    nonisolated private func isOwnPackage(_ url: URL, for saveOperation: NSDocument.SaveOperationType) -> Bool {
        let own: URL? = switch saveOperation {
        case .saveOperation, .autosaveInPlaceOperation: fileURL
        case .autosaveElsewhereOperation: autosavedContentsFileURL
        default: nil
        }
        return own?.standardizedFileURL == url.standardizedFileURL && FileManager.default.fileExists(atPath: url.path)
    }

    /// Changes after the first save and when the user renames or moves the package.
    nonisolated override var fileURL: URL? {
        didSet {
            guard let fileURL else { return }
            contents.withLock { $0.mediaStore }.use(package: fileURL)
        }
    }
}
