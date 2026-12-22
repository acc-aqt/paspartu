import SwiftUI

@main struct CollageApp: App {
    var body: some Scene {
        WindowGroup {
            EditorWindow()
        }
        .defaultSize(width: 720, height: 960)
        .commands {
            FileCommands()
            EditCommands()
            ViewCommands()
        }
    }
}
