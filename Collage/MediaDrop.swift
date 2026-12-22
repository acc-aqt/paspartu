import AppKit
import CollageCore
import SwiftUI
import UniformTypeIdentifiers

/// Accepts files from Finder, and media that other apps deliver after the drop, as Apple Photos does.
struct MediaDrop: DropDelegate {
    static let acceptedTypes: [UTType] = [.fileURL, .image, .livePhoto, .movie]

    @Binding var target: ImportTarget?
    let targetAt: (_ point: CGPoint, _ fileCount: Int) -> ImportTarget
    let importMedia: ([URL], ImportTarget) -> Void
    let receiveMedia: (MediaTransfer, ImportTarget) -> Void

    private func target(of info: DropInfo) -> ImportTarget {
        targetAt(info.location, info.itemProviders(for: Self.acceptedTypes).count)
    }

    func dropEntered(info: DropInfo) {
        target = target(of: info)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        target = target(of: info)
        return DropProposal(operation: .copy)
    }

    func dropExited(info: DropInfo) {
        target = nil
    }

    func performDrop(info: DropInfo) -> Bool {
        target = nil
        let destination = target(of: info)
        // SwiftUI's item providers don't report failed file promises, so promises are read from the pasteboard.
        let items = NSPasteboard(name: .drag).readObjects(
            forClasses: [NSFilePromiseReceiver.self, NSURL.self], options: [.urlReadingFileURLsOnly: true]) ?? []
        let files = items.compactMap { $0 as? URL }
        if !files.isEmpty && files.count == items.count {
            importMedia(files, destination)
            return true
        }

        let transfer = MediaTransfer()
        if items.isEmpty {
            let providers = info.itemProviders(for: [.image, .movie])
            guard !providers.isEmpty else { return false }
            providers.forEach(transfer.receive)
        }
        for item in items {
            if let promise = item as? NSFilePromiseReceiver {
                transfer.receive(promise)
            } else if let file = item as? URL {
                transfer.addDelivery(name: file.lastPathComponent, fileCount: 1).receive(.success(file))
            }
        }
        receiveMedia(transfer, destination)
        return true
    }
}

private extension MediaTransfer {
    /// Must be called while the drop is being performed.
    func receive(_ promise: NSFilePromiseReceiver) {
        let delivery = addDelivery(name: nil, fileCount: 1)
        promise.receivePromisedFiles(atDestination: folder, operationQueue: .main) { file, error in
            MainActor.assumeIsolated {
                delivery.receive(error == nil ? .success(file) : .failure(ImportError.downloadFailed))
            }
        }
        // Known only now. One promise can stand for several files, such as a Live Photo's still and movie.
        delivery.name = promise.fileNames.first
        delivery.fileCount = max(promise.fileNames.count, promise.fileTypes.count, 1)
    }
}
