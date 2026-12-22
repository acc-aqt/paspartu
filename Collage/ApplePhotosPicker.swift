import CollageCore
import PhotosUI
import SwiftUI

extension View {
    /// The system's Photos picker. It runs outside the app, which only receives what the user picks.
    func applePhotosPicker(
        target: Binding<ImportTarget?>, receiveMedia: @escaping (MediaTransfer, ImportTarget) -> Void
    ) -> some View {
        let isPresented = Binding { target.wrappedValue != nil } set: { if !$0 { target.wrappedValue = nil } }
        return sheet(isPresented: isPresented) {
            if let destination = target.wrappedValue {
                ApplePhotosPicker(selectionLimit: destination == .page ? 0 : 1) { providers in
                    target.wrappedValue = nil
                    guard !providers.isEmpty else { return }
                    let transfer = MediaTransfer()
                    providers.forEach(transfer.receive)
                    receiveMedia(transfer, destination)
                }
                .frame(width: 760, height: 560)
            }
        }
    }
}

private struct ApplePhotosPicker: NSViewControllerRepresentable {
    /// 0 means no limit.
    let selectionLimit: Int
    /// Gets nothing when the user cancels.
    let onFinish: ([NSItemProvider]) -> Void

    func makeNSViewController(context: Context) -> PHPickerViewController {
        var configuration = PHPickerConfiguration()
        // Live Photos count as images and arrive as stills.
        configuration.filter = .any(of: [.images, .videos])
        configuration.selection = .ordered
        configuration.selectionLimit = selectionLimit
        // Originals, such as HEIC, instead of converted copies.
        configuration.preferredAssetRepresentationMode = .current
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = context.coordinator
        return picker
    }

    func updateNSViewController(_ picker: PHPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onFinish: onFinish)
    }

    final class Coordinator: PHPickerViewControllerDelegate {
        private let onFinish: ([NSItemProvider]) -> Void

        init(onFinish: @escaping ([NSItemProvider]) -> Void) {
            self.onFinish = onFinish
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            onFinish(results.map(\.itemProvider))
        }
    }
}
