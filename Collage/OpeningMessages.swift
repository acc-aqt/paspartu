import CollageCore
import SwiftUI

extension ProjectPackageError: @retroactive LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .unsupportedVersion:
            String(localized: "This project was saved in a format that this version of the app can’t open.")
        case .damaged:
            String(localized: "This project can’t be opened because it is damaged.")
        }
    }

    public var recoverySuggestion: String? {
        switch self {
        case .unsupportedVersion(let version):
            String(localized: "It uses format version \(version), and this app supports version \(Project.currentFormatVersion). Try a newer version of the app. The project was not changed.")
        case .damaged:
            String(localized: "Its project file is missing or can’t be read. If you have a backup, open that instead.")
        }
    }
}

extension View {
    /// The message about media files that were missing when the project was opened.
    func missingMediaAlert(window: WindowState) -> some View {
        let isShown = Binding { window.missingMediaCount > 0 } set: { if !$0 { window.missingMediaCount = 0 } }
        return alert(
            "Some media is missing", isPresented: isShown,
            actions: { Button("OK") {} },
            message: {
                Text("Missing files: \(window.missingMediaCount). Their frames are empty now, and everything else was opened.")
            })
    }
}
