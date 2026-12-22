import CollageCore
import SwiftUI

struct ExportFailure {
    let kind: ExportKind
    let error: any Error

    fileprivate var title: Text {
        switch kind {
        case .image: Text("The image couldn’t be exported")
        case .video: Text("The video couldn’t be exported")
        }
    }

    fileprivate var message: String {
        switch error as? ExportError {
        case .unreadableMedia(let name?):
            String(localized: "“\(name)” can’t be read. It may be damaged or missing.")
        case .unreadableMedia(nil):
            String(localized: "A photo or clip can’t be read. It may be damaged or missing.")
        case .diskFull:
            String(localized: "There isn’t enough free space on the disk. Make room and try again.")
        case .destinationNotWritable:
            String(localized: "The file can’t be saved there. Choose another folder or name.")
        case .renderingFailed:
            String(localized: "The page couldn’t be drawn. Try again.")
        case nil:
            error.localizedDescription
        }
    }
}

extension View {
    func exportFailureAlert(_ failure: Binding<ExportFailure?>) -> some View {
        let isShown = Binding { failure.wrappedValue != nil } set: { if !$0 { failure.wrappedValue = nil } }
        return alert(
            failure.wrappedValue?.title ?? Text(verbatim: ""), isPresented: isShown, presenting: failure.wrappedValue,
            actions: { _ in Button("OK") {} }, message: { Text(verbatim: $0.message) })
    }
}
