import CollageCore
import CoreGraphics
import Foundation
import Testing

/// The first frame starts at (68, 68) and is 944 x 584, so a square photo covers it at 944 x 944.
@MainActor @Suite struct CroppingTests {
    let folder: TestFolder
    let editor = Editor()

    init() throws {
        folder = try TestFolder()
    }

    private var frame: Frame { editor.project.frames[0] }

    private var mediaRect: CGRect {
        guard let media = frame.media else { return .null }
        return frame.crop.mediaRect(for: media.pixelSize, in: frame.rect)
    }

    private func startCropping(width: Int = 300, height: Int = 300) async throws {
        let photo = try folder.photo("photo.png", width: width, height: height)
        _ = await editor.importMedia(from: [photo], onto: .frame(frame.id))
        editor.beginCropping(frame.id)
    }

    private func dragMedia(_ translations: CGSize...) {
        editor.beginCropGesture(.drag)
        for translation in translations { editor.dragMedia(by: translation) }
        editor.endCropGesture(.drag)
    }

    private func zoomMedia(by factor: CGFloat, around point: CGPoint) {
        editor.beginCropGesture(.pinch)
        editor.zoomMedia(by: factor, around: point, during: .pinch)
        editor.endCropGesture(.pinch)
    }

    private func expectMedia(at expected: CGRect, sourceLocation: SourceLocation = #_sourceLocation) {
        let rect = mediaRect
        let isClose = abs(rect.minX - expected.minX) < 0.01 && abs(rect.minY - expected.minY) < 0.01
            && abs(rect.width - expected.width) < 0.01 && abs(rect.height - expected.height) < 0.01
        #expect(isClose, "\(rect) instead of \(expected)", sourceLocation: sourceLocation)
    }

    // MARK: Moving

    @Test func draggingMovesTheMediaWithThePointer() async throws {
        try await startCropping()
        let rect = frame.rect

        dragMedia(CGSize(width: 0, height: 60), CGSize(width: 0, height: 100))

        expectMedia(at: CGRect(x: 68, y: -12, width: 944, height: 944))
        #expect(frame.rect == rect)
    }

    @Test func mediaStopsAtItsEdgesAndTurnsBackWithoutADeadZone() async throws {
        try await startCropping()

        editor.beginCropGesture(.drag)
        editor.dragMedia(by: CGSize(width: 700, height: 5000))
        expectMedia(at: CGRect(x: 68, y: 68, width: 944, height: 944))
        editor.dragMedia(by: CGSize(width: 690, height: 4990))
        expectMedia(at: CGRect(x: 68, y: 58, width: 944, height: 944))
        editor.dragMedia(by: CGSize(width: 0, height: -5000))
        expectMedia(at: CGRect(x: 68, y: -292, width: 944, height: 944))
    }

    /// Turned on its side, the 600 x 300 photo covers the frame at 944 x 1888.
    @Test(arguments: [
        (RotationDirection.clockwise, CGSize(width: 0, height: 5000), CGPoint(x: 0.1547, y: 0.5)),
        (.clockwise, CGSize(width: 0, height: -5000), CGPoint(x: 0.8453, y: 0.5)),
        (.counterclockwise, CGSize(width: 0, height: 5000), CGPoint(x: 0.8453, y: 0.5)),
        (.counterclockwise, CGSize(width: 0, height: -5000), CGPoint(x: 0.1547, y: 0.5)),
    ])
    func rotatedMediaFollowsThePointerAndStopsAtItsEdges(
        direction: RotationDirection, translation: CGSize, focus: CGPoint
    ) async throws {
        try await startCropping(width: 600, height: 300)
        editor.rotateSelection(direction)

        dragMedia(translation)

        expectMedia(at: CGRect(x: 68, y: translation.height > 0 ? 68 : 652 - 1888, width: 944, height: 1888))
        #expect(abs(frame.crop.focus.x - focus.x) < 0.001 && abs(frame.crop.focus.y - focus.y) < 0.001)
    }

    @Test func aDragThatCannotMoveAnythingIsNotAnUndoStep() async throws {
        try await startCropping(width: 944, height: 584)
        let before = editor.project

        dragMedia(CGSize(width: 50, height: 50))

        #expect(editor.project == before)
        editor.undo()
        #expect(frame.media == nil)
    }

    // MARK: Zooming

    @Test func zoomingKeepsTheMediaUnderThePointer() async throws {
        try await startCropping()

        // The top left corner of the frame, which is 180 px below the top of the photo.
        zoomMedia(by: 2, around: CGPoint(x: 68, y: 68))

        expectMedia(at: CGRect(x: 68, y: -292, width: 1888, height: 1888))
    }

    @Test func zoomingRotatedMediaKeepsItUnderThePointer() async throws {
        try await startCropping(width: 600, height: 300)
        editor.rotateSelection(.clockwise)

        zoomMedia(by: 2, around: CGPoint(x: 1012, y: 360))

        expectMedia(at: CGRect(x: 1012 - 1888, y: 360 - 1888, width: 1888, height: 3776))
    }

    @Test func zoomingOutStopsWhenTheMediaJustCoversTheFrame() async throws {
        try await startCropping()
        zoomMedia(by: 3, around: CGPoint(x: 68, y: 68))

        zoomMedia(by: 0.01, around: CGPoint(x: 1012, y: 652))

        #expect(frame.crop.zoom == 1)
        #expect(mediaRect.width == 944)
        #expect(mediaRect.contains(frame.rect))
    }

    @Test func zoomingInStopsAtTheLimitWithoutADeadZone() async throws {
        try await startCropping()
        let center = CGPoint(x: 540, y: 360)
        zoomMedia(by: 100, around: center)
        #expect(frame.crop.zoom == 8)
        let atLimit = editor.project

        zoomMedia(by: 2, around: CGPoint(x: 68, y: 68))
        #expect(editor.project == atLimit)
        zoomMedia(by: 0.5, around: center)
        #expect(frame.crop.zoom == 4)
    }

    // MARK: Undo

    @Test(arguments: [CropGesture.scroll, .pinch])
    func oneGestureIsOneUndoStep(gesture: CropGesture) async throws {
        try await startCropping()
        let before = editor.project
        editor.beginCropGesture(gesture)
        for _ in 1...10 { editor.zoomMedia(by: 1.1, around: CGPoint(x: 300, y: 300), during: gesture) }
        editor.endCropGesture(gesture)
        let zoomed = editor.project
        dragMedia(CGSize(width: 10, height: 0), CGSize(width: 30, height: 0))

        editor.undo()
        #expect(editor.project == zoomed)
        editor.undo()
        #expect(editor.project == before)
        #expect(editor.croppingFrame == frame.id)
        editor.redo()
        #expect(editor.project == zoomed)
    }

    @Test func undoDuringAGestureRevertsItAndIgnoresTheRest() async throws {
        try await startCropping()
        let before = editor.project
        editor.beginCropGesture(.drag)
        editor.dragMedia(by: CGSize(width: 0, height: 50))

        editor.undo()
        editor.dragMedia(by: CGSize(width: 0, height: 90))
        editor.endCropGesture(.drag)

        #expect(editor.project == before)
        #expect(editor.canRedo)
    }

    @Test func theLateEndOfAScrollDoesNotEndTheNextDrag() async throws {
        try await startCropping()
        let before = editor.project
        editor.beginCropGesture(.scroll)
        editor.beginCropGesture(.drag)
        editor.dragMedia(by: CGSize(width: 0, height: 50))
        editor.endCropGesture(.scroll)
        editor.dragMedia(by: CGSize(width: 0, height: 90))
        editor.endCropGesture(.drag)

        expectMedia(at: CGRect(x: 68, y: -22, width: 944, height: 944))
        editor.undo()
        #expect(editor.project == before)
    }

    // MARK: Crop mode

    @Test func anEmptyFrameHasNothingToCrop() {
        editor.beginCropping(frame.id)

        #expect(editor.croppingFrame == nil)
    }

    @Test func croppingSelectsItsFrameAndEndsWhenAnotherIsSelected() async throws {
        try await startCropping()
        #expect(editor.selection == [frame.id])

        editor.select([frame.id])
        #expect(editor.croppingFrame == frame.id)
        editor.select([editor.project.frames[1].id])
        #expect(editor.croppingFrame == nil)
    }

    @Test func endingCropModeKeepsTheCropAndTheSelection() async throws {
        try await startCropping()
        let before = editor.project
        editor.beginCropGesture(.drag)
        editor.dragMedia(by: CGSize(width: 0, height: 50))
        let cropped = editor.project

        editor.endCropping()
        editor.dragMedia(by: CGSize(width: 0, height: 90))

        #expect(editor.croppingFrame == nil)
        #expect(editor.project == cropped)
        #expect(editor.selection == [frame.id])
        editor.undo()
        #expect(editor.project == before)
    }

    @Test func deletingTheFrameEndsCropMode() async throws {
        try await startCropping()

        editor.deleteSelection()
        #expect(editor.croppingFrame == nil)
        editor.undo()

        #expect(editor.croppingFrame == nil)
    }

    @Test func undoingTheMediaEndsCropMode() async throws {
        try await startCropping()

        editor.undo()

        #expect(frame.media == nil)
        #expect(editor.croppingFrame == nil)
    }

    @Test func undoingTheFrameItselfEndsCropMode() async throws {
        try await startCropping()
        editor.duplicateSelection()
        let copy = try #require(editor.selection.first)
        editor.beginCropping(copy)
        #expect(editor.croppingFrame == copy)

        editor.undo()

        #expect(editor.croppingFrame == nil)
    }

    @Test func arrowKeysLeaveTheFrameWhereItIsWhileCropping() async throws {
        try await startCropping()
        let before = editor.project

        editor.nudgeSelection(by: CGSize(width: 1, height: 0))

        #expect(editor.project == before)
    }

    @Test func aLayoutChosenDuringAGestureIsItsOwnStep() async throws {
        try await startCropping()
        editor.beginCropGesture(.scroll)
        editor.zoomMedia(by: 2, around: CGPoint(x: 540, y: 360), during: .scroll)
        let zoomed = editor.project

        editor.endGestures()
        editor.perform(.applyLayout(.stackOf4))
        editor.endCropGesture(.scroll)
        #expect(editor.project != zoomed)
        #expect(frame.crop == Crop())
        editor.undo()

        #expect(editor.project == zoomed)
    }

    @Test func savingAndReopeningKeepsTheCrop() async throws {
        try await startCropping()
        editor.rotateSelection(.counterclockwise)
        zoomMedia(by: 1.5, around: CGPoint(x: 100, y: 100))
        let package = folder.url.appending(path: "Story.paspartu")

        try ProjectPackage.save(editor.project, mediaStore: editor.mediaStore, to: package)

        #expect(try ProjectPackage.open(package).project == editor.project)
    }

    // MARK: Result

    @Test func theExportShowsTheChosenPart() async throws {
        let photo = try folder.photo("photo.png", width: 400, height: 400, color: .red) {
            $0.fill(CGRect(x: 200, y: 0, width: 200, height: 200), with: .blue)
        }
        _ = await editor.importMedia(from: [photo], onto: .frame(frame.id))
        editor.beginCropping(frame.id)
        editor.rotateSelection(.clockwise)

        // The blue quarter is now at the bottom right. Its inner corner goes to the center of the frame's top left
        // quarter.
        zoomMedia(by: 2, around: CGPoint(x: 540, y: 360))
        dragMedia(CGSize(width: -236, height: -146))

        let output = folder.url.appending(path: "page.png")
        try await editor.exportImage(format: .png, scale: .x1, to: output)
        let page = try Pixels(file: output)
        #expect(page[308, 218].isClose(to: .blue))
        #expect(page[1009, 649].isClose(to: .blue))
        #expect(page[300, 218].isClose(to: .red))
        #expect(page[308, 210].isClose(to: .red))
        #expect(page[540, 654] == .white)
    }

    @Test func theWholeMediaIsShownWhereTheCropPutsIt() async throws {
        try await startCropping()
        dragMedia(CGSize(width: 0, height: 80))
        let area = CGRect(x: -100, y: -200, width: 1280, height: 2320)

        let whole = try #require(editor.project.showingWholeMedia(of: frame.id, in: area))

        #expect(whole.pageSize == area.size)
        #expect(whole.frames.map(\.rect) == [CGRect(x: 168, y: 168, width: 944, height: 944)])
        #expect(whole.frames[0].crop.mediaRect(for: CGSize(width: 300, height: 300), in: whole.frames[0].rect)
            == whole.frames[0].rect)
    }
}
