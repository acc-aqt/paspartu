import CollageCore
import CoreGraphics
import Foundation
import Testing

@MainActor @Suite struct TidyTests {
    let editor = Editor()

    private var rects: [CGRect] { editor.project.frames.map(\.rect) }

    /// Puts the frames of a layout at these places, in the layout's order.
    private func arrange(_ layout: Layout, _ rects: [CGRect]) {
        editor.perform(.applyLayout(layout))
        editor.perform(.setFrameRects(Dictionary(uniqueKeysWithValues: zip(editor.project.frames.map(\.id), rects))))
    }

    // MARK: Proportions

    @Test func unevenRowsKeepTheirRelativeHeights() {
        arrange(.stackOf3, [
            CGRect(x: 40, y: 30, width: 900, height: 600),
            CGRect(x: 90, y: 700, width: 944, height: 400),
            CGRect(x: 68, y: 1105, width: 700, height: 200),
        ])

        editor.perform(.tidy)

        #expect(rects == [
            CGRect(x: 68, y: 68, width: 944, height: 876),
            CGRect(x: 68, y: 960, width: 944, height: 584),
            CGRect(x: 68, y: 1560, width: 944, height: 292),
        ])
    }

    @Test func framesSideBySideKeepTheirRelativeWidths() {
        arrange(.wideAboveTwo, [
            CGRect(x: 68, y: 68, width: 944, height: 300),
            CGRect(x: 68, y: 400, width: 300, height: 900), CGRect(x: 420, y: 400, width: 500, height: 900),
        ])

        editor.perform(.tidy)

        #expect(rects == [
            CGRect(x: 68, y: 68, width: 944, height: 442),
            CGRect(x: 68, y: 526, width: 348, height: 1326), CGRect(x: 432, y: 526, width: 580, height: 1326),
        ])
    }

    @Test func aRowIsAsHighAsItsFramesOnAverage() {
        arrange(.twoAboveWide, [
            CGRect(x: 68, y: 68, width: 464, height: 700), CGRect(x: 548, y: 68, width: 464, height: 500),
            CGRect(x: 68, y: 800, width: 944, height: 1200),
        ])

        editor.perform(.tidy)

        #expect(rects.map(\.height) == [589, 589, 1179])
        #expect(rects.map(\.minY) == [68, 68, 673])
    }

    @Test func aSingleFrameFillsThePage() {
        editor.perform(.deleteFrames(Set(editor.project.frames.dropFirst().map(\.id))))

        editor.perform(.tidy)

        #expect(rects == [CGRect(x: 68, y: 68, width: 944, height: 1784)])
    }

    // MARK: Irregular pages

    @Test func slightlyOverlappingAndMisalignedFramesAreStillRows() {
        arrange(.grid2x2, [
            CGRect(x: 50, y: 40, width: 500, height: 900), CGRect(x: 530, y: 90, width: 500, height: 900),
            CGRect(x: 80, y: 900, width: 500, height: 900), CGRect(x: 560, y: 960, width: 500, height: 900),
        ])

        editor.perform(.tidy)

        #expect(rects == [
            CGRect(x: 68, y: 68, width: 464, height: 884), CGRect(x: 548, y: 68, width: 464, height: 884),
            CGRect(x: 68, y: 968, width: 464, height: 884), CGRect(x: 548, y: 968, width: 464, height: 884),
        ])
    }

    @Test func aFramePartlyOffThePageComesBackWithItsWholeSize() {
        arrange(.stackOf2, [
            CGRect(x: -400, y: -300, width: 944, height: 884), CGRect(x: 500, y: 1500, width: 944, height: 884),
        ])

        editor.perform(.tidy)

        #expect(rects == Layout.stackOf2.frameRects(pageSize: editor.project.pageSize, margin: 68, gap: 16))
    }

    @Test func rowsFollowThePageAndStackingOrderStays() {
        let ids = editor.project.frames.map(\.id)
        arrange(.stackOf3, [
            CGRect(x: 68, y: 1200, width: 944, height: 600), CGRect(x: 68, y: 600, width: 944, height: 600),
            CGRect(x: 68, y: 0, width: 944, height: 600),
        ])

        editor.perform(.tidy)

        #expect(editor.project.frames.map(\.id) == ids)
        #expect(rects.map(\.minY) == [1268, 668, 68])
    }

    // MARK: Pages that are not rows

    @Test(arguments: [
        // Three side by side.
        (Layout.stackOf3, [
            CGRect(x: 0, y: 0, width: 300, height: 900), CGRect(x: 320, y: 0, width: 300, height: 900),
            CGRect(x: 640, y: 0, width: 300, height: 900),
        ]),
        // Two on top of each other beside a tall one.
        (.stackOf3, [
            CGRect(x: 0, y: 0, width: 500, height: 1800), CGRect(x: 520, y: 0, width: 500, height: 890),
            CGRect(x: 520, y: 910, width: 500, height: 890),
        ]),
        // One lies on the other.
        (.stackOf2, [CGRect(x: 0, y: 0, width: 900, height: 900), CGRect(x: 500, y: 400, width: 300, height: 300)]),
        // Each covers more than half of the other, in both directions.
        (.stackOf2, [CGRect(x: 0, y: 0, width: 900, height: 900), CGRect(x: 400, y: 400, width: 900, height: 900)]),
    ])
    func isUnavailableWhenFramesAreNotInRowsOfOneOrTwo(layout: Layout, places: [CGRect]) {
        arrange(layout, places)
        let before = editor.project

        #expect(!editor.project.canTidy)
        editor.perform(.tidy)

        #expect(editor.project == before)
    }

    @Test(arguments: [(449.0, false), (450.0, true)])
    func aFrameCanCoverUpToHalfOfTheNext(top: Double, canTidy: Bool) {
        arrange(.stackOf2, [
            CGRect(x: 68, y: 0, width: 944, height: 900), CGRect(x: 68, y: top, width: 944, height: 900),
        ])

        #expect(editor.project.canTidy == canTidy)
    }

    @Test func isUnavailableWithoutFrames() {
        editor.perform(.deleteFrames(Set(editor.project.frames.map(\.id))))

        #expect(!editor.project.canTidy)
    }

    // MARK: Repeating

    @Test func tidyingTwiceChangesNothingTheSecondTime() {
        arrange(.grid2x2, [
            CGRect(x: 10.4, y: 33.3, width: 333.3, height: 517.7), CGRect(x: 400, y: 20, width: 611, height: 499.1),
            CGRect(x: 0, y: 600, width: 701.9, height: 1009), CGRect(x: 690, y: 640, width: 307.7, height: 1100),
        ])
        editor.perform(.tidy)
        let tidied = editor.project
        #expect(rects.allSatisfy { $0 == $0.integral })

        editor.perform(.tidy)

        #expect(editor.project == tidied)
    }

    @Test(arguments: Layout.allCases)
    func aFreshLayoutIsAlreadyTidy(layout: Layout) throws {
        let editor = Editor(project: try Project().with(margin: 61, gap: 17))
        editor.perform(.applyLayout(layout))
        let before = editor.project

        editor.perform(.tidy)

        #expect(before.canTidy)
        #expect(editor.project == before)
    }

    @Test func tidyIsOneUndoStep() {
        arrange(.stackOf2, [
            CGRect(x: 0, y: 0, width: 500, height: 500), CGRect(x: 0, y: 700, width: 500, height: 900),
        ])
        let before = editor.project

        editor.perform(.tidy)
        #expect(editor.project != before)
        editor.undo()

        #expect(editor.project == before)
    }
}
