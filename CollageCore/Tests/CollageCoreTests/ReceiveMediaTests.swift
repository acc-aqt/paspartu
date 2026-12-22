import CollageCore
import CoreGraphics
import Foundation
import Testing
import UniformTypeIdentifiers

@MainActor @Suite struct ReceiveMediaTests {
    let folder: TestFolder
    let editor = Editor()
    let transfer = MediaTransfer()

    init() throws {
        folder = try TestFolder()
    }

    private func exportedPage() async throws -> Pixels {
        let output = folder.url.appending(path: "page.png")
        try await editor.exportImage(format: .png, scale: .x1, to: output)
        return try Pixels(file: output)
    }

    @Test func aPhotoFromAnotherAppIsCopiedIntoTheProjectUpright() async throws {
        let photo = try folder.photo("IMG_1.heic", width: 400, height: 300, color: .red, orientation: .right) {
            $0.fill(CGRect(x: 200, y: 0, width: 200, height: 300), with: .blue)
        }
        transfer.receive(try #require(NSItemProvider(contentsOf: photo)))

        let failures = await editor.importMedia(from: transfer, onto: .page)

        #expect(failures.isEmpty)
        #expect(editor.project.frames[0].media?.pixelSize == CGSize(width: 300, height: 400))
        #expect(!FileManager.default.fileExists(atPath: transfer.folder.path))
        try FileManager.default.removeItem(at: photo)
        let page = try await exportedPage()
        #expect(page[540, 300].isClose(to: .red))
        #expect(page[540, 420].isClose(to: .blue))
    }

    @Test func theStillOfALivePhotoIsUsed() async throws {
        let still = try folder.photo("IMG_1.heic", color: .green)
        let movie = try folder.file("IMG_1.MOV", containing: Data("movie".utf8))
        let delivery = transfer.addDelivery(name: nil, fileCount: 2)
        delivery.receive(.success(movie))
        delivery.receive(.success(still))

        let failures = await editor.importMedia(from: transfer, onto: .page)

        #expect(failures.isEmpty)
        #expect(editor.project.frames.map { $0.media != nil } == [true, false, false])
        #expect(try await exportedPage()[540, 360].isClose(to: .green))
    }

    @Test func aProviderThatOffersAMovieFirstStillGivesTheStill() async throws {
        let still = try folder.photo("IMG_1.heic", color: .green)
        let movie = try folder.file("IMG_1.mov", containing: Data("movie".utf8))
        let provider = NSItemProvider()
        for file in [movie, still] {
            provider.registerFileRepresentation(for: try #require(UTType(filenameExtension: file.pathExtension))) {
                $0(file, false, nil)
                return nil
            }
        }
        transfer.receive(provider)

        #expect(await editor.importMedia(from: transfer, onto: .page).isEmpty)
        #expect(try await exportedPage()[540, 360].isClose(to: .green))
    }

    @Test func aClipFromAnotherAppIsAdded() async throws {
        let clip = try await folder.clip("IMG_1.mov", TestClip(secondsPerPicture: 0.1))
        transfer.receive(try #require(NSItemProvider(contentsOf: clip)))

        #expect(await editor.importMedia(from: transfer, onto: .page).isEmpty)

        #expect(editor.project.frames[0].media?.clip != nil)
    }

    @Test func aClipThatSharesItsNameWithAPhotoIsAddedToo() async throws {
        let clip = try await folder.clip("IMG_1.mov", TestClip(secondsPerPicture: 0.1, contentIdentifier: UUID().uuidString))
        for file in [try folder.photo("IMG_1.heic", contentIdentifier: UUID().uuidString), clip] {
            transfer.addDelivery(name: nil, fileCount: 1).receive(.success(file))
        }

        #expect(await editor.importMedia(from: transfer, onto: .page).isEmpty)

        #expect(editor.project.frames.map { $0.media.map { $0.clip != nil } } == [false, true])
    }

    @Test(arguments: [true, false])
    func aLivePhotoThatArrivesAsTwoSeparateFilesIsAStill(fromFinder: Bool) async throws {
        let identifier = UUID().uuidString
        let clip = try await folder.clip("B.mov", TestClip(secondsPerPicture: 0.1, contentIdentifier: identifier))
        let files = [clip, try folder.photo("A.heic", contentIdentifier: identifier)]

        let failures: [ImportFailure]
        if fromFinder {
            failures = await editor.importMedia(from: files, onto: .page)
        } else {
            for file in files { transfer.addDelivery(name: nil, fileCount: 1).receive(.success(file)) }
            failures = await editor.importMedia(from: transfer, onto: .page)
        }

        #expect(failures.isEmpty)
        #expect(editor.project.frames.map { $0.media.map { $0.clip != nil } } == [false, nil, nil])
    }

    @Test func aDamagedClipIsReported() async throws {
        let movie = try folder.file("IMG_2.mov", containing: Data("movie".utf8))
        let provider = try #require(NSItemProvider(contentsOf: movie))
        provider.suggestedName = "IMG_2"
        transfer.receive(provider)

        let failures = await editor.importMedia(from: transfer, onto: .page)

        #expect(failures.map(\.fileName) == ["IMG_2.mov"])
        #expect(failures.map { $0.error as? ImportError } == [.unreadableFile])
    }

    @Test func photosKeepTheirOrderEvenIfTheyHaveTheSameNameAndArriveInAnotherOrder() async throws {
        let first = SlowDownload(of: try folder.photo("a.png", color: .green), name: "IMG_1")
        let second = SlowDownload(of: try folder.photo("b.png", color: .blue), name: "IMG_1")
        transfer.receive(first.provider)
        transfer.receive(second.provider)
        async let failures = editor.importMedia(from: transfer, onto: .page)

        await second.finish()
        await first.finish()

        #expect(await failures.isEmpty)
        let page = try await exportedPage()
        #expect(page[540, 510].isClose(to: .green))
        #expect(page[540, 1410].isClose(to: .blue))
    }

    @Test func aFailedDownloadIsReportedAndTheOtherPhotosAreAdded() async throws {
        let failing = SlowDownload(of: try folder.photo("a.png"), name: "IMG_1")
        transfer.receive(failing.provider)
        transfer.receive(try #require(NSItemProvider(contentsOf: try folder.photo("IMG_2.png", color: .blue))))
        async let failures = editor.importMedia(from: transfer, onto: .page)

        await failing.fail()

        #expect(await failures.map(\.fileName) == ["IMG_1"])
        #expect(await failures.map { $0.error as? ImportError } == [.downloadFailed])
        #expect(try await exportedPage()[540, 360].isClose(to: .blue))
        #expect(!FileManager.default.fileExists(atPath: transfer.folder.path))
    }

    @Test func cancellingKeepsWhatHasArrivedAndDoesNotWaitForTheRest() async throws {
        let stuck = SlowDownload(of: try folder.photo("a.png"), name: "IMG_1")
        transfer.receive(stuck.provider)
        let arrived = transfer.addDelivery(name: "IMG_2", fileCount: 1)
        arrived.receive(.success(try folder.photo("IMG_2.png", color: .blue)))
        async let failures = editor.importMedia(from: transfer, onto: .page)
        let request = await stuck.started()

        transfer.cancel()

        #expect(await failures.map(\.fileName) == ["IMG_1"])
        #expect(await failures.map { $0.error as? ImportError } == [.downloadCancelled])
        #expect(stuck.progress.isCancelled)
        #expect(try await exportedPage()[540, 360].isClose(to: .blue))

        request?.call(try folder.photo("late.png"), false, nil)
        try await Task.sleep(for: .milliseconds(100))
        #expect(editor.project.frames.map { $0.media != nil } == [true, false, false])
        #expect(!FileManager.default.fileExists(atPath: transfer.folder.path))
    }

    @Test func stoppingTheImportAddsNothingAndStopsTheDownload() async throws {
        let stuck = SlowDownload(of: try folder.photo("a.png"), name: "IMG_1")
        transfer.receive(stuck.provider)
        transfer.addDelivery(name: "IMG_2", fileCount: 1).receive(.success(try folder.photo("IMG_2.png")))
        let before = editor.project
        let task = Task { await editor.importMedia(from: transfer, onto: .page) }
        _ = await stuck.started()

        task.cancel()

        #expect(await task.value.isEmpty)
        #expect(stuck.progress.isCancelled)
        #expect(editor.project == before)
        #expect(!FileManager.default.fileExists(atPath: transfer.folder.path))
    }

    @Test func stoppingTheImportOfFilesAddsNothing() async throws {
        let photo = try folder.photo("a.png")
        let before = editor.project
        let task = Task { await editor.importMedia(from: [photo, photo], onto: .page) }

        task.cancel()

        #expect(await task.value.isEmpty)
        #expect(editor.project == before)
    }

    @Test func progressFollowsTheDownload() async throws {
        let download = SlowDownload(of: try folder.photo("a.png"), name: "IMG_1")
        transfer.receive(download.provider)
        let other = transfer.addDelivery(name: "IMG_2", fileCount: 1)
        async let failures = editor.importMedia(from: transfer, onto: .page)
        let request = await download.started()
        #expect(transfer.progress.fractionCompleted == 0)

        download.progress.completedUnitCount = 50
        try await Task.sleep(for: .milliseconds(100))
        let halfway = transfer.progress.fractionCompleted
        #expect(halfway > 0 && halfway < 0.5)

        other.receive(.success(try folder.photo("b.png")))
        #expect(transfer.progress.fractionCompleted >= halfway + 0.5)
        request?.call(try folder.photo("c.png"), false, nil)
        #expect(await failures.isEmpty)
    }

    @Test func aPhotoWhoseFrameIsGoneFillsTheFirstEmptyFrame() async throws {
        transfer.receive(try #require(NSItemProvider(contentsOf: try folder.photo("a.png", color: .blue))))

        let failures = await editor.importMedia(from: transfer, onto: .frame(UUID()))

        #expect(failures.isEmpty)
        #expect(try await exportedPage()[540, 360].isClose(to: .blue))
    }
}

/// A provider whose file arrives when the test says so.
@MainActor private final class SlowDownload {
    /// Item providers allow calling this on any thread, but the SDK doesn't mark it as sendable.
    struct Completion: @unchecked Sendable {
        let call: (URL?, Bool, (any Error)?) -> Void
    }

    let provider = NSItemProvider()
    let progress = Progress(totalUnitCount: 100)
    private let file: URL
    private let requests = AsyncStream.makeStream(of: Completion.self)

    init(of file: URL, name: String) {
        self.file = file
        provider.suggestedName = name
        provider.registerFileRepresentation(for: UTType(filenameExtension: file.pathExtension)!) { [requests, progress] in
            requests.continuation.yield(Completion(call: $0))
            return progress
        }
    }

    func finish() async {
        await started()?.call(file, false, nil)
    }

    func fail() async {
        await started()?.call(nil, false, URLError(.notConnectedToInternet))
    }

    func started() async -> Completion? {
        for await request in requests.stream { return request }
        return nil
    }
}
