import AppKit
import CollageCore
import SwiftUI

/// The windows belong to `ProjectDocument`. SwiftUI only provides the menus.
@main struct CollageApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate

    var body: some Scene {
        Settings {
            EmptyView()
        }
        .commands {
            CommandGroup(replacing: .appSettings) {}
            DocumentCommands(documents: appDelegate.documents)
            FileCommands(documents: appDelegate.documents)
            EditCommands()
            ArrangeCommands()
            ViewCommands()
            TipsCommands()
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let documents = OpenDocuments()
    private var hasFinishedLaunching = false
    private var hasFinishedRestoring = false

    func applicationWillFinishLaunching(_ notification: Notification) {
        NotificationCenter.default.addObserver(
            self, selector: #selector(didFinishRestoringWindows),
            name: NSApplication.didFinishRestoringWindowsNotification, object: nil)
    }

    @objc private func didFinishRestoringWindows() {
        guard !hasFinishedRestoring else { return }
        hasFinishedRestoring = true
        // macOS holds back a file to open until now. Let it arrive first, or there would be an extra empty window.
        DispatchQueue.main.async { self.openFirstProjectIfNeeded() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        MediaStore.removeLeftovers()
        hasFinishedLaunching = true
        openFirstProjectIfNeeded()
    }

    /// SwiftUI turns off AppKit's own untitled document. Restoring windows can end before or after launching, and
    /// `launchIsDefaultUserInfoKey` doesn't help: it is also false if there was old state but nothing to restore.
    private func openFirstProjectIfNeeded() {
        guard hasFinishedLaunching, hasFinishedRestoring else { return }
        if documents.documents.isEmpty, !documents.isOpeningFile { documents.newDocument(nil) }
    }

    /// Without unsaved changes, AppKit quits without reviewing the projects.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard documents.isImporting else { return .terminateNow }
        guard documents.stopImportsForQuitting() else { return .terminateCancel }
        guard documents.hasEditedDocuments else { return .terminateNow }
        // Some media arrived while the user was asked. Quitting again reviews and saves it.
        DispatchQueue.main.async { sender.terminate(nil) }
        return .terminateCancel
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        // AppKit brings back a minimized window itself.
        if !hasVisibleWindows, documents.documents.isEmpty { documents.newDocument(nil) }
        return true
    }
}
