import Foundation
import UniformTypeIdentifiers

/// Media that another app hands over in one go, such as photos that Apple Photos still downloads from iCloud.
/// The files wait in a temporary folder until `Editor.importMedia(from:onto:)` has copied them into the project.
@MainActor public final class MediaTransfer {
    public let folder: URL
    public let progress = Progress(totalUnitCount: 0)
    private var deliveries: [MediaDelivery] = []
    /// Tells `MediaStore.removeLeftovers` not to clean up the folder.
    private let lock: FolderLock?

    public init(temporaryRoot: URL = MediaStore.defaultTemporaryRoot) {
        folder = temporaryRoot.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        // If this fails, so does writing every file, and those errors are reported.
        lock = try? FolderLock.creating(folder)
    }

    /// Adds an item whose files something else writes into `folder`.
    public func addDelivery(name: String?, fileCount: Int) -> MediaDelivery {
        let itemProgress = Progress(totalUnitCount: Int64(fileCount))
        addProgress(itemProgress)
        return addDelivery(name: name, fileCount: fileCount, progress: itemProgress)
    }

    public func receive(_ provider: NSItemProvider) {
        let delivery = addDelivery(name: provider.suggestedName, fileCount: 1, progress: nil)
        guard let type = Self.preferredType(of: provider) else {
            return delivery.receive(.failure(ImportError.unsupportedFormat))
        }
        // Names can repeat within a transfer, so every file gets its own folder.
        let destination = folder.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let loading = provider.loadFileRepresentation(forTypeIdentifier: type) { file, _ in
            let result = Result {
                guard let file else { throw ImportError.downloadFailed }
                return try Self.keep(file, in: destination)
            }
            Task { @MainActor in delivery.receive(result) }
        }
        addProgress(loading)
    }

    /// Stops waiting. Files that have arrived are still imported.
    public func cancel() {
        for delivery in deliveries { delivery.cancel() }
        progress.cancel()
    }

    private func addDelivery(name: String?, fileCount: Int, progress: Progress?) -> MediaDelivery {
        let delivery = MediaDelivery(name: name, fileCount: fileCount, progress: progress)
        deliveries.append(delivery)
        return delivery
    }

    private func addProgress(_ itemProgress: Progress) {
        progress.totalUnitCount += 1
        progress.addChild(itemProgress, withPendingUnitCount: 1)
    }

    /// The provider deletes its file as soon as its callback returns.
    private nonisolated static func keep(_ file: URL, in destination: URL) throws -> URL {
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: false)
        let copy = destination.appending(path: file.lastPathComponent)
        try FileManager.default.copyItem(at: file, to: copy)
        return copy
    }

    /// A Live Photo offers its still next to other types.
    private static func preferredType(of provider: NSItemProvider) -> String? {
        let offered = provider.registeredTypeIdentifiers
        func first(conformingTo types: [UTType]) -> String? {
            offered.first { UTType($0).map { type in types.contains(where: type.conforms) } ?? false }
        }
        return first(conformingTo: PhotoFile.supportedTypes) ?? first(conformingTo: ClipFile.supportedTypes)
            ?? first(conformingTo: [.data])
    }

    func waitUntilFinished() async {
        for delivery in deliveries { await delivery.waitUntilFinished() }
    }

    var files: [URL] {
        deliveries.flatMap(\.filesWithoutLivePhotoMovies)
    }

    var failures: [ImportFailure] {
        deliveries.flatMap(\.failures)
    }
}

/// One item of a transfer. It can consist of several files.
@MainActor public final class MediaDelivery {
    private(set) var files: [URL] = []
    private(set) var failures: [ImportFailure] = []
    /// Shown in messages about this item.
    public var name: String?
    /// How many files to wait for.
    public var fileCount: Int {
        didSet { progress?.totalUnitCount = Int64(fileCount) }
    }
    private let progress: Progress?
    private let finished = AsyncStream.makeStream(of: Never.self)
    private var isFinished = false

    init(name: String?, fileCount: Int, progress: Progress?) {
        self.name = name
        self.fileCount = fileCount
        self.progress = progress
    }

    /// Call this once for every file. Files that arrive after cancelling are ignored.
    public func receive(_ result: Result<URL, any Error>) {
        guard !isFinished else { return }
        switch result {
        case .success(let file): files.append(file)
        case .failure(let error): fail(error)
        }
        progress?.completedUnitCount += 1
        if files.count + failures.count >= fileCount { finish() }
    }

    func cancel() {
        guard !isFinished else { return }
        if files.isEmpty { fail(ImportError.downloadCancelled) }
        finish()
    }

    /// One item with a still and a movie of the same name is a Live Photo. Pairs that arrive as separate items are
    /// recognized by `LivePhoto`.
    var filesWithoutLivePhotoMovies: [URL] {
        func name(_ file: URL) -> String { file.deletingPathExtension().lastPathComponent }
        let stillNames = Set(files.filter { $0.hasType(.image) }.map(name))
        return files.filter { !($0.hasType(.movie) && stillNames.contains(name($0))) }
    }

    func waitUntilFinished() async {
        for await _ in finished.stream {}
    }

    private func fail(_ error: any Error) {
        failures.append(ImportFailure(fileName: name ?? "", error: error))
    }

    private func finish() {
        isFinished = true
        finished.continuation.finish()
    }
}

private extension URL {
    func hasType(_ type: UTType) -> Bool {
        UTType(filenameExtension: pathExtension)?.conforms(to: type) ?? false
    }
}

extension Editor {
    /// Waits for the files and imports them together. Returns what failed, and deletes the temporary files. Cancelling
    /// the task also stops the downloads and adds nothing, unlike `MediaTransfer.cancel`.
    public func importMedia(from transfer: MediaTransfer, onto target: ImportTarget) async -> [ImportFailure] {
        defer { try? FileManager.default.removeItem(at: transfer.folder) }
        await transfer.waitUntilFinished()
        if Task.isCancelled { transfer.cancel() }
        return await importMedia(from: transfer.files, arrivedWith: transfer.failures, onto: target)
    }
}
