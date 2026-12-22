import CollageCore
import CoreGraphics
import Testing

@MainActor @Suite struct AlignmentTests {
    let editor = Editor()

    /// Three frames of different sizes. The last one is not selected.
    private func arrangeAndSelectTwo() {
        arrange([
            CGRect(x: 100, y: 200, width: 300, height: 400),
            CGRect(x: 250, y: 700, width: 500, height: 100),
            CGRect(x: 10, y: 1000, width: 50, height: 50),
        ])
        editor.select(Set(editor.project.frames.prefix(2).map(\.id)))
    }

    private func arrange(_ rects: [CGRect]) {
        let ids = editor.project.frames.map(\.id)
        editor.perform(.setFrameRects(Dictionary(uniqueKeysWithValues: zip(ids, rects))))
    }

    private var rects: [CGRect] { editor.project.frames.map(\.rect) }

    @Test(arguments: [
        (FrameAlignment.left, CGPoint(x: 100, y: 200), CGPoint(x: 100, y: 700)),
        (.center, CGPoint(x: 275, y: 200), CGPoint(x: 175, y: 700)),
        (.right, CGPoint(x: 450, y: 200), CGPoint(x: 250, y: 700)),
        (.top, CGPoint(x: 100, y: 200), CGPoint(x: 250, y: 200)),
        (.middle, CGPoint(x: 100, y: 300), CGPoint(x: 250, y: 450)),
        (.bottom, CGPoint(x: 100, y: 400), CGPoint(x: 250, y: 700)),
    ])
    func severalFramesAlignWithinTheirBounds(alignment: FrameAlignment, first: CGPoint, second: CGPoint) {
        arrangeAndSelectTwo()

        editor.alignSelection(alignment)

        #expect(rects == [
            CGRect(origin: first, size: CGSize(width: 300, height: 400)),
            CGRect(origin: second, size: CGSize(width: 500, height: 100)),
            CGRect(x: 10, y: 1000, width: 50, height: 50),
        ])
    }

    @Test(arguments: [
        (FrameAlignment.left, CGPoint(x: 68, y: 200)),
        (.center, CGPoint(x: 390, y: 200)),
        (.right, CGPoint(x: 712, y: 200)),
        (.top, CGPoint(x: 100, y: 68)),
        (.middle, CGPoint(x: 100, y: 760)),
        (.bottom, CGPoint(x: 100, y: 1452)),
    ])
    func aSingleFrameAlignsToTheMarginsAndThePageCenter(alignment: FrameAlignment, origin: CGPoint) {
        arrangeAndSelectTwo()
        editor.select([editor.project.frames[0].id])

        editor.alignSelection(alignment)

        #expect(rects[0] == CGRect(origin: origin, size: CGSize(width: 300, height: 400)))
    }

    @Test func aligningIsOneUndoStepAndDoingItAgainChangesNothing() {
        arrange([
            CGRect(x: 0, y: 0, width: 100, height: 100),
            CGRect(x: 1, y: 200, width: 99, height: 100),
            CGRect(x: 51, y: 400, width: 50, height: 100),
        ])
        let before = editor.project
        editor.selectAll()

        editor.alignSelection(.center)
        let aligned = editor.project
        #expect(rects.allSatisfy { $0.minX == $0.minX.rounded() })
        editor.alignSelection(.center)

        #expect(editor.project == aligned)
        editor.undo()
        #expect(editor.project == before)
    }

    @Test func alignedEdgesLandOnTheSameWholePixel() {
        arrange([
            CGRect(x: 100, y: 0, width: 200.3, height: 100),
            CGRect(x: 100, y: 200, width: 150.6, height: 100),
        ])
        editor.select(Set(editor.project.frames.prefix(2).map(\.id)))

        editor.alignSelection(.right)

        #expect(rects[0].maxX == 300)
        #expect(rects[1].maxX == 300)
        #expect(rects[1].width == 150.6)
    }

    @Test func aligningNothingIsNoStep() {
        editor.alignSelection(.left)

        #expect(!editor.canUndo)
    }

    @Test func spacingMakesTheGapsEqualAndKeepsTheOuterFrames() {
        // The stacking order differs from the order on the page.
        arrange([
            CGRect(x: 0, y: 900, width: 100, height: 100),
            CGRect(x: 300, y: 100, width: 100, height: 200),
            CGRect(x: 40, y: 310, width: 100, height: 300),
        ])
        let before = editor.project
        editor.selectAll()

        editor.spaceSelection(.vertically)

        #expect(rects == [
            CGRect(x: 0, y: 900, width: 100, height: 100),
            CGRect(x: 300, y: 100, width: 100, height: 200),
            CGRect(x: 40, y: 450, width: 100, height: 300),
        ])
        editor.undo()
        #expect(editor.project == before)
    }

    @Test func spacingHorizontallyStaysOnWholePixels() {
        arrange([
            CGRect(x: 0, y: 0, width: 100, height: 100),
            CGRect(x: 110, y: 50, width: 101, height: 100),
            CGRect(x: 400, y: 0, width: 100, height: 100),
        ])
        editor.selectAll()

        editor.spaceSelection(.horizontally)
        let spaced = editor.project

        #expect(rects.map(\.minX) == [0, 200, 400])
        #expect(rects[1].minY == 50)
        editor.spaceSelection(.horizontally)
        #expect(editor.project == spaced)
    }

    @Test func framesThatDoNotFitOverlapWithEquallySpacedCenters() {
        arrange([
            CGRect(x: 0, y: 0, width: 100, height: 100),
            CGRect(x: 90, y: 0, width: 400, height: 100),
            CGRect(x: 300, y: 0, width: 200, height: 100),
        ])
        editor.selectAll()

        editor.spaceSelection(.horizontally)

        #expect(rects.map(\.midX) == [50, 225, 400])
    }

    @Test func spacingNeedsThreeFrames() {
        arrangeAndSelectTwo()
        let before = editor.project
        #expect(!editor.canSpaceSelection)

        editor.spaceSelection(.vertically)
        #expect(editor.project == before)

        editor.selectAll()
        #expect(editor.canSpaceSelection)
    }
}
