import CollageCore
import SwiftUI

extension View {
    /// The open dialog for photos and clips, and the message about files that could not be added.
    func mediaFileImport(window: WindowState, importMedia: @escaping ([URL], ImportTarget) -> Void) -> some View {
        modifier(MediaFileImport(window: window, importMedia: importMedia))
    }
}

private struct MediaFileImport: ViewModifier {
    @Bindable var window: WindowState
    let importMedia: ([URL], ImportTarget) -> Void

    func body(content: Content) -> some View {
        content
            .fileImporter(
                isPresented: $window.isChoosingFiles, allowedContentTypes: PhotoFile.supportedTypes + ClipFile.supportedTypes,
                allowsMultipleSelection: true
            ) { result in
                if case .success(let urls) = result { importMedia(urls, .page) }
            }
            .alert(
                "Some files couldn’t be added", isPresented: hasFailures,
                actions: { Button("OK") {} },
                message: { Text(verbatim: window.importFailures.map(\.message).joined(separator: "\n")) })
    }

    private var hasFailures: Binding<Bool> {
        Binding { !window.importFailures.isEmpty } set: { if !$0 { window.importFailures = [] } }
    }
}

private extension ImportFailure {
    var message: String {
        let fileName = fileName.isEmpty ? String(localized: "Unnamed file") : fileName
        return switch error as? ImportError {
        case .unsupportedFormat:
            String(localized: "“\(fileName)” isn’t a supported photo or clip. Use JPG, PNG, WebP, HEIC, MP4 or MOV.")
        case .rawPhoto:
            String(localized: "“\(fileName)” is a raw photo, which isn’t supported. Convert it to JPG or HEIC first.")
        case .unsupportedCodec:
            String(localized: "“\(fileName)” uses a video codec that isn’t supported. Convert the clip to H.264 or HEVC first.")
        case .unreadableFile:
            String(localized: "“\(fileName)” can’t be read. It may be damaged or missing.")
        case .downloadFailed:
            String(localized: "“\(fileName)” couldn’t be received. If it is in iCloud, check your internet connection and try again.")
        case .downloadCancelled:
            String(localized: "“\(fileName)” wasn’t added because its download was cancelled.")
        case nil:
            String(localized: "“\(fileName)” couldn’t be added: \(error.localizedDescription)")
        }
    }
}
