import CollageCore
import CoreGraphics
import Foundation
import Testing

@MainActor @Suite struct DropFilesTests {
    let folder: TestFolder
    let editor = Editor()

    init() throws {
        folder = try TestFolder()
    }

    /// The n-th photo is n × 10 px wide, which `photos` shows.
    private func files(_ numbers: ClosedRange<Int>) throws -> [URL] {
        try numbers.map { try folder.photo("\($0).png", width: $0 * 10, height: 10) }
    }

    private func drop(_ numbers: ClosedRange<Int>, onto target: ImportTarget = .page) async throws {
        #expect(await editor.importMedia(from: try files(numbers), onto: target).isEmpty)
    }

    private var photos: [Int] { editor.project.photoNumbers }

    private var rects: [CGRect] { editor.project.frames.map(\.rect) }

    private func center(of frame: Frame) -> CGPoint { CGPoint(x: frame.rect.midX, y: frame.rect.midY) }

    /// The frames of a layout as the user gets them by picking it on a new page.
    private func rects(of layout: Layout) -> [CGRect] {
        let editor = Editor()
        editor.perform(.applyLayout(layout))
        return editor.project.frames.map(\.rect)
    }

    // MARK: Untouched page

    @Test(arguments: [(2, Layout.stackOf2), (3, .stackOf3), (4, .stackOf4)])
    func severalFilesFillTheMatchingStackFromTopToBottom(count: Int, stack: Layout) async throws {
        try await drop(1...count)

        #expect(editor.project.layout == stack)
        #expect(photos == Array(1...count))
        #expect(rects == rects(of: stack))
        editor.undo()
        #expect(editor.project.layout == .stackOf3)
        #expect(photos == [0, 0, 0])
        #expect(!editor.canUndo)
    }

    @Test func aSingleFileFillsTheFirstFrameAndKeepsTheLayout() async throws {
        try await drop(1...1)

        #expect(editor.project.layout == .stackOf3)
        #expect(photos == [1, 0, 0])
    }

    @Test func moreThanFourFilesFillAStackOfFourAndTheRestGoesOnTop() async throws {
        try await drop(1...6)

        #expect(editor.project.layout == .stackOf4)
        #expect(photos == [1, 2, 3, 4, 5, 6])
        #expect(Array(rects.prefix(4)) == rects(of: .stackOf4))
        #expect(Array(rects.suffix(2)) == [
            CGRect(x: 548, y: 68, width: 464, height: 434), CGRect(x: 548, y: 518, width: 464, height: 434),
        ])
        editor.undo()
        #expect(!editor.canUndo)
    }

    @Test func theFrameUnderThePointerDoesNotMatterForSeveralFiles() async throws {
        let middle = CGPoint(x: 540, y: 960)
        #expect(editor.project.importTarget(at: middle, fileCount: 2) == .page)

        try await drop(1...2, onto: .frame(editor.project.frames[1].id))

        #expect(editor.project.layout == .stackOf2)
        #expect(photos == [1, 2])
    }

    @Test func filesThatFailDoNotCount() async throws {
        let text = try folder.file("notes.txt", containing: Data("hello".utf8))
        let good = try files(1...2)

        let failures = await editor.importMedia(from: [text, good[0], text, good[1]], onto: .page)

        #expect(failures.count == 2)
        #expect(editor.project.layout == .stackOf2)
        #expect(photos == [1, 2])
    }

    // MARK: What counts as untouched

    @Test func aPageIsUntouchedAfterPickingALayout() async throws {
        editor.perform(.applyLayout(.grid2x2))

        try await drop(1...3)

        #expect(editor.project.layout == .stackOf3)
        #expect(photos == [1, 2, 3])
    }

    @Test func aPageIsUntouchedAgainAfterUndo() async throws {
        try await drop(1...1)
        editor.perform(.deleteFrames([editor.project.frames[1].id]))
        editor.undo()
        editor.undo()

        try await drop(1...2)

        #expect(editor.project.layout == .stackOf2)
    }

    @Test func untouchedIsKnownAfterReopening() async throws {
        let data = try JSONEncoder().encode(editor.project)
        let reopened = Editor(project: try JSONDecoder().decode(Project.self, from: data))

        _ = await reopened.importMedia(from: try files(1...2), onto: .page)

        #expect(reopened.project.layout == .stackOf2)
    }

    @Test func aPageWithAMovedFrameIsChanged() async throws {
        let frame = editor.project.frames[1]
        editor.perform(.setFrameRects([frame.id: frame.rect.offsetBy(dx: 1, dy: 0)]))
        let before = rects

        try await drop(1...2)

        #expect(photos == [1, 2, 0])
        #expect(rects == before)
    }

    @Test func aPageWithMediaIsChanged() async throws {
        try await drop(1...1)

        try await drop(2...3)

        #expect(editor.project.layout == .stackOf3)
        #expect(photos == [1, 2, 3])
    }

    @Test func filesThatArriveLateFollowThePageAsItIsThen() async throws {
        let transfer = MediaTransfer()
        let deliveries = [1, 2].map { transfer.addDelivery(name: "\($0)", fileCount: 1) }
        async let failures = editor.importMedia(from: transfer, onto: .page)
        editor.perform(.deleteFrames([editor.project.frames[0].id]))
        let before = rects

        for (delivery, file) in zip(deliveries, try files(1...2)) { delivery.receive(.success(file)) }

        #expect(await failures.isEmpty)
        #expect(photos == [1, 2])
        #expect(rects == before)
    }

    // MARK: Changed page

    @Test func emptyFramesAreFilledFromTopToBottomBeforeNewFramesAreAdded() async throws {
        let frames = editor.project.frames
        editor.perform(.setFrameRects([frames[0].id: frames[2].rect, frames[2].id: frames[0].rect]))
        try await drop(9...9, onto: .frame(frames[1].id))

        try await drop(1...3)

        #expect(photos == [2, 9, 1, 3])
        #expect(rects.last == CGRect(x: 548, y: 68, width: 464, height: 584))
        editor.undo()
        #expect(photos == [0, 9, 0])
    }

    @Test func aSingleFileReplacesTheMediaOfTheFrameItIsDroppedOn() async throws {
        try await drop(1...3)
        let middle = editor.project.frames[1]
        #expect(editor.project.importTarget(at: center(of: middle), fileCount: 1) == .frame(middle.id))

        try await drop(4...4, onto: .frame(middle.id))

        #expect(photos == [1, 4, 3])
    }

    @Test func severalFilesNeverReplaceMedia() async throws {
        try await drop(1...1)
        let filled = editor.project.frames[0]
        #expect(editor.project.importTarget(at: center(of: filled), fileCount: 3) == .page)

        try await drop(2...4, onto: .frame(filled.id))

        #expect(photos == [1, 2, 3, 4])
    }

    @Test func theFirstOfSeveralFilesGoesToTheEmptyFrameTheyAreDroppedOn() async throws {
        try await drop(1...1)
        let bottom = editor.project.frames[2]
        #expect(editor.project.importTarget(at: center(of: bottom), fileCount: 2) == .frame(bottom.id))

        try await drop(2...3, onto: .frame(bottom.id))

        #expect(photos == [1, 3, 2])
    }

    @Test func severalFilesOfWhichOnlyOneCanBeReadReplaceNothing() async throws {
        try await drop(1...1)
        let files = [try folder.file("notes.txt", containing: Data("hello".utf8))] + (try files(2...2))

        #expect(await editor.importMedia(from: files, onto: .frame(editor.project.frames[0].id)).count == 1)

        #expect(photos == [1, 2, 0])
    }

    @Test func severalDownloadsOfWhichOnlyOneArrivesReplaceNothing() async throws {
        try await drop(1...1)
        let transfer = MediaTransfer()
        transfer.addDelivery(name: "a", fileCount: 1).receive(.failure(ImportError.downloadFailed))
        transfer.addDelivery(name: "b", fileCount: 1).receive(.success(try files(2...2)[0]))

        #expect(await editor.importMedia(from: transfer, onto: .frame(editor.project.frames[0].id)).count == 1)

        #expect(photos == [1, 2, 0])
    }

    @Test func aNewFrameTakesAFreePlaceInTheLayout() async throws {
        try await drop(1...3)
        editor.perform(.deleteFrames([editor.project.frames[1].id]))

        try await drop(4...4)

        #expect(photos == [1, 3, 4])
        #expect(rects.last == rects(of: .stackOf3)[1])
    }

    @Test(arguments: Layout.allCases)
    func newFramesLeaveAPartOfEveryOtherFrameVisible(layout: Layout) async throws {
        editor.perform(.applyLayout(layout))
        for number in 1...12 { try await drop(number...number) }

        #expect(editor.project.frames.count == 12)
        let page = CGRect(origin: .zero, size: editor.project.pageSize)
        let points = stride(from: 10.0, to: page.width, by: 20).flatMap { x in
            stride(from: 10.0, to: page.height, by: 20).map { CGPoint(x: x, y: $0) }
        }
        let visible = Set(points.compactMap { editor.project.frame(at: $0)?.id })
        #expect(visible.count == 12)
    }

    @Test func addingFilesDuringADragIsItsOwnUndoStep() async throws {
        let frame = editor.project.frames[0]
        editor.select([frame.id])
        editor.beginDrag(.move)
        editor.drag(by: CGSize(width: 20, height: 0))

        try await drop(1...1)
        editor.undo()

        #expect(photos == [0, 0, 0])
        #expect(editor.project.frames[0].rect == frame.rect.offsetBy(dx: 20, dy: 0))
    }
}
