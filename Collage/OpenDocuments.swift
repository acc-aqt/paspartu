import AppKit
import Observation

/// The app's document controller. It also tells the menus which project is in front and which were opened recently.
/// AppKit shares the first controller that is created, so the app delegate creates it.
@Observable final class OpenDocuments: NSDocumentController {
    private(set) var current: ProjectDocument?
    private(set) var recent: [URL] = []

    /// True until every file that is being opened has a window or an error message.
    var isOpeningFile: Bool { filesBeingOpened > 0 }
    @ObservationIgnored private var filesBeingOpened = 0
    @ObservationIgnored private var observers: [any NSObjectProtocol] = []

    override init() {
        super.init()
        recent = recentDocumentURLs
        observe(NSWindow.didBecomeMainNotification) { documents, document in
            documents.current = document
        }
        observe(NSWindow.willCloseNotification) { documents, document in
            if documents.current === document { documents.current = nil }
        }
        // Renaming and moving a project change the list without any other sign.
        observers.append(NotificationCenter.default.addObserver(
            forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateRecent() }
        })
    }

    private func updateRecent() {
        if recent != recentDocumentURLs { recent = recentDocumentURLs }
    }

    @available(*, unavailable) required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    private func observe(
        _ name: Notification.Name, change: @escaping @MainActor @Sendable (OpenDocuments, ProjectDocument) -> Void
    ) {
        observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) {
            [weak self] notification in
            let window = notification.object as? NSWindow
            MainActor.assumeIsolated {
                guard let self, let document = window?.windowController?.document as? ProjectDocument else { return }
                change(self, document)
            }
        })
    }

    override func noteNewRecentDocumentURL(_ url: URL) {
        super.noteNewRecentDocumentURL(url)
        updateRecent()
    }

    override func clearRecentDocuments(_ sender: Any?) {
        super.clearRecentDocuments(sender)
        updateRecent()
    }

    /// AppKit calls this first when the user quits with unsaved changes. It saves and closes projects that have a file
    /// without asking them.
    override func reviewUnsavedDocuments(
        withAlertTitle title: String?, cancellable: Bool, delegate: Any?, didReviewAllSelector: Selector?,
        contextInfo: UnsafeMutableRawPointer?
    ) {
        guard stopImportsForQuitting() else {
            return StopImportAlert.refuse(
                self, delegate: delegate, selector: didReviewAllSelector, contextInfo: contextInfo)
        }
        super.reviewUnsavedDocuments(
            withAlertTitle: title, cancellable: cancellable, delegate: delegate,
            didReviewAllSelector: didReviewAllSelector, contextInfo: contextInfo)
    }

    /// Asks first if media is still being added. Returns false if the user wants to wait for it.
    func stopImportsForQuitting() -> Bool {
        guard isImporting else { return true }
        if StopImportAlert.forQuitting().runModal() == .alertFirstButtonReturn { return false }
        for window in projectWindows { window.stopImports() }
        return true
    }

    var isImporting: Bool { projectWindows.contains(where: \.isImporting) }

    private var projectWindows: [WindowState] { documents.compactMap { ($0 as? ProjectDocument)?.window } }

    /// Every way of opening a file ends up here, including Finder and the Dock.
    override func openDocument(
        withContentsOf url: URL, display displayDocument: Bool,
        completionHandler: @escaping (NSDocument?, Bool, (any Error)?) -> Void
    ) {
        filesBeingOpened += 1
        super.openDocument(withContentsOf: url, display: displayDocument) { document, wasAlreadyOpen, error in
            self.filesBeingOpened -= 1
            completionHandler(document, wasAlreadyOpen, error)
        }
    }

    /// macOS uses this to bring back the projects of the last session, and drops errors without telling the user.
    override func reopenDocument(
        for url: URL?, withContentsOf contentsURL: URL, display displayDocument: Bool,
        completionHandler: @escaping (NSDocument?, Bool, (any Error)?) -> Void
    ) {
        super.reopenDocument(for: url, withContentsOf: contentsURL, display: displayDocument) {
            document, wasAlreadyOpen, error in
            completionHandler(document, wasAlreadyOpen, error)
            guard error != nil else { return }
            // Opening it again shows the usual message. Restoring has to end first, because the message waits for the user.
            DispatchQueue.main.async { self.open(url ?? contentsURL) }
        }
    }

    /// Opens a project, or brings its window to the front if it is already open.
    func open(_ url: URL) {
        openDocument(withContentsOf: url, display: true) { _, _, error in
            if let error { NSApp.presentError(error) }
        }
    }
}
