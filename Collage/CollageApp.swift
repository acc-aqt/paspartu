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
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let documents = OpenDocuments()

    func applicationDidFinishLaunching(_ notification: Notification) {
        MediaStore.removeLeftovers()
        // SwiftUI turns off AppKit's own untitled document. It is not wanted when a file or old windows are opened.
        let isDefaultLaunch = notification.userInfo?[NSApplication.launchIsDefaultUserInfoKey] as? Bool ?? true
        if isDefaultLaunch { documents.newDocument(nil) }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows { documents.newDocument(nil) }
        return true
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        urls.forEach(documents.open)
    }
}
