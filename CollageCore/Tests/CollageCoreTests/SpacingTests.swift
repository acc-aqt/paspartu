import CollageCore
import CoreGraphics
import Foundation
import Testing

@MainActor @Suite struct SpacingTests {
    let editor = Editor()

    private var rects: [CGRect] { editor.project.frames.map(\.rect) }

    private func setRects(_ rects: [CGRect]) {
        editor.perform(.setFrameRects(Dictionary(uniqueKeysWithValues: zip(editor.project.frames.map(\.id), rects))))
    }

    private func drag(_ spacing: PageSpacing, through values: [CGFloat]) {
        editor.beginDrag(spacing)
        for value in values { editor.drag(spacingTo: value) }
        editor.endDrag()
    }

    // MARK: Result

    @Test func framesFollowTheMarginAndGapLive() {
        editor.beginDrag(.margin)
        editor.drag(spacingTo: 100)

        #expect(editor.project.margin == 100)
        #expect(rects == [
            CGRect(x: 100, y: 100, width: 880, height: 563), CGRect(x: 100, y: 679, width: 880, height: 562),
            CGRect(x: 100, y: 1257, width: 880, height: 563),
        ])
        editor.endDrag()

        drag(.gap, through: [0])
        #expect(editor.project.gap == 0)
        #expect(rects.map(\.minY) == [100, 673, 1247])
        #expect(rects.map(\.maxY) == [673, 1247, 1820])
    }

    @Test func unevenRowsKeepTheirProportions() {
        setRects([
            CGRect(x: 68, y: 68, width: 944, height: 876), CGRect(x: 68, y: 960, width: 944, height: 584),
            CGRect(x: 68, y: 1560, width: 944, height: 292),
        ])

        drag(.gap, through: [40])

        #expect(rects.map(\.height) == [852, 568, 284])
        #expect(rects.map(\.minY) == [68, 960, 1568])
    }

    @Test func roundingDoesNotAddUpDuringADrag() {
        let uneven = [
            CGRect(x: 68, y: 68, width: 944, height: 817), CGRect(x: 68, y: 901, width: 944, height: 613),
            CGRect(x: 68, y: 1530, width: 944, height: 322),
        ]
        setRects(uneven)

        drag(.margin, through: (0...200).map { CGFloat($0) } + [90])
        let slow = rects
        editor.undo()
        drag(.margin, through: [90])

        #expect(rects == slow)
    }

    @Test func returningToTheStartingValueRestoresThePage() {
        setRects([
            CGRect(x: 20, y: 50, width: 500, height: 600), CGRect(x: 68, y: 700, width: 944, height: 500),
            CGRect(x: 68, y: 1300, width: 800, height: 400),
        ])
        let before = editor.project
        editor.undo()
        #expect(editor.canRedo)
        editor.redo()

        drag(.gap, through: [16, 30, 16.3])

        #expect(editor.project == before)
        editor.undo()
        #expect(editor.project != before)
    }

    @Test(arguments: [(-20.0, 0.0), (33.6, 34), (900, 200)])
    func theMarginIsAWholeNumberWithinItsRange(requested: CGFloat, expected: CGFloat) {
        drag(.margin, through: [requested])

        #expect(editor.project.margin == expected)
    }

    @Test(arguments: Layout.allCases)
    func everyLayoutHasRoomAtTheLargestSpacing(layout: Layout) {
        editor.perform(.applyLayout(layout))

        drag(.margin, through: [PageSpacing.margin.range.upperBound])
        drag(.gap, through: [PageSpacing.gap.range.upperBound])

        #expect(editor.project.canTidy)
        #expect(rects.allSatisfy { $0.width >= 100 && $0.height >= 100 })
    }

    // MARK: Other pages

    @Test func framesThatAreNotRowsStayWhileTheSettingChanges() {
        setRects([
            CGRect(x: 0, y: 0, width: 300, height: 900), CGRect(x: 320, y: 0, width: 300, height: 900),
            CGRect(x: 640, y: 0, width: 300, height: 900),
        ])
        let before = rects

        drag(.margin, through: [40])

        #expect(rects == before)
        #expect(editor.project.margin == 40)
        editor.perform(.applyLayout(.stackOf2))
        #expect(rects[0].origin == CGPoint(x: 40, y: 40))
    }

    @Test func anUntouchedPageStaysUntouched() async throws {
        let folder = try TestFolder()
        drag(.gap, through: [17])
        drag(.gap, through: [18])
        drag(.margin, through: [61])
        editor.perform(.tidy)
        let photo = try folder.photo("a.png")

        _ = await editor.importMedia(from: [photo, photo], onto: .page)

        #expect(editor.project.layout == .stackOf2)
        #expect(editor.project.frames.count == 2)
    }

    @Test func mediaAddedDuringADragEndsIt() async throws {
        let folder = try TestFolder()
        let photo = try folder.photo("a.png")
        editor.beginDrag(.margin)
        editor.drag(spacingTo: 80)
        _ = await editor.importMedia(from: [photo, photo], onto: .page)

        editor.drag(spacingTo: 100)

        #expect(editor.project.margin == 80)
        #expect(editor.project.frames.compactMap(\.media).count == 2)
        #expect(rects == Layout.stackOf2.frameRects(pageSize: editor.project.pageSize, margin: 80, gap: 16))
        editor.undo()
        #expect(editor.project.margin == 80)
        #expect(editor.project.layout == .stackOf3)
    }

    // MARK: Undo and saving

    @Test func oneSliderDragIsOneUndoStep() {
        let before = editor.project

        drag(.margin, through: [60, 50, 40])
        let after = editor.project
        editor.undo()

        #expect(editor.project == before)
        #expect(!editor.canUndo)
        editor.redo()
        #expect(editor.project == after)
    }

    @Test func aDragThatWasUndoneIgnoresTheRestOfItsMovement() {
        let before = editor.project
        editor.beginDrag(.margin)
        editor.drag(spacingTo: 40)

        editor.undo()
        editor.drag(spacingTo: 30)

        #expect(editor.project == before)
        #expect(editor.canRedo)
    }

    @Test func aSingleChangeIsItsOwnStep() {
        editor.perform(.setSpacing(.gap, to: 20))
        editor.perform(.setSpacing(.gap, to: 24))

        #expect(rects.map(\.height) == [579, 578, 579])
        editor.undo()
        #expect(editor.project.gap == 20)
    }

    @Test func settingsAreSavedAndNewProjectsUseTheDefaults() throws {
        let folder = try TestFolder()
        let package = folder.url.appending(path: "Story.paspartu")
        drag(.margin, through: [40])
        drag(.gap, through: [8])
        editor.changeBackground(to: PageColor(red: 0.2, green: 0.4, blue: 0.6))

        try ProjectPackage.save(editor.project, mediaStore: editor.mediaStore, to: package)
        let reopened = try ProjectPackage.open(package).project

        #expect(reopened == editor.project)
        #expect(reopened.margin == 40)
        #expect(reopened.gap == 8)
        #expect(reopened.background == PageColor(red: 0.2, green: 0.4, blue: 0.6))
        #expect(Editor().project.margin == 68)
        #expect(Editor().project.gap == 16)
        #expect(Editor().project.background == .white)
    }
}
