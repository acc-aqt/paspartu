import CollageCore
import CoreGraphics
import Foundation
import Testing

/// The default page is 1080 x 1920 with a margin of 68, a gap of 16 and frames of 944 x 584 at y = 68, 668 and 1268.
@MainActor @Suite struct SnappingTests {
    let editor = Editor()

    private func place(_ rects: [CGRect]) {
        let frames = editor.project.frames
        editor.perform(.setFrameRects(Dictionary(uniqueKeysWithValues: zip(frames.map(\.id), rects))))
        editor.perform(.deleteFrames(Set(frames.dropFirst(rects.count).map(\.id))))
    }

    private func beginDrag(_ kind: FrameDrag, frames indexes: [Int] = [0]) {
        editor.select(Set(indexes.map { editor.project.frames[$0].id }))
        editor.beginDrag(kind)
    }

    private func rect(_ index: Int = 0) -> CGRect { editor.project.frames[index].rect }

    @Test(arguments: [
        (CGSize(width: -125, height: -137), CGPoint(x: 68, y: 68)),
        (CGSize(width: 605, height: 1455), CGPoint(x: 812, y: 1652)),
    ])
    func aMovedFrameSnapsToTheMargin(translation: CGSize, expected: CGPoint) {
        place([CGRect(x: 200, y: 200, width: 200, height: 200)])
        beginDrag(.move)

        editor.drag(by: translation, snapDistance: 10)

        #expect(rect() == CGRect(origin: expected, size: CGSize(width: 200, height: 200)))
    }

    @Test func aMovedFrameSnapsToThePageCenter() {
        place([CGRect(x: 200, y: 200, width: 200, height: 200)])
        beginDrag(.move)

        editor.drag(by: CGSize(width: 245, height: 657), snapDistance: 10)

        #expect(rect().origin == CGPoint(x: 440, y: 860))
        #expect(editor.snapGuides == [.verticalLine(x: 540), .horizontalLine(y: 960)])
    }

    @Test(arguments: [
        (CGFloat(303), CGFloat(300), "left edges"),
        (497, 500, "left edge to right edge"),
        (195, 200, "right edge to left edge"),
        (404, 400, "right edges"),
        (354, 350, "centers"),
    ])
    func aMovedFrameSnapsToAnotherFrame(x: CGFloat, expected: CGFloat, alignment: String) {
        place([CGRect(x: 800, y: 1300, width: 100, height: 100), CGRect(x: 300, y: 300, width: 200, height: 200)])
        beginDrag(.move)

        editor.drag(by: CGSize(width: x - 800, height: 0), snapDistance: 10)

        #expect(rect().origin == CGPoint(x: expected, y: 1300), "\(alignment)")
    }

    @Test(arguments: [
        (CGPoint(x: 519, y: 337), CGPoint(x: 516, y: 337), CGRect(x: 500, y: 337, width: 16, height: 100)),
        (CGPoint(x: 181, y: 337), CGPoint(x: 184, y: 337), CGRect(x: 284, y: 337, width: 16, height: 100)),
        (CGPoint(x: 337, y: 513), CGPoint(x: 337, y: 516), CGRect(x: 337, y: 500, width: 100, height: 16)),
        (CGPoint(x: 337, y: 187), CGPoint(x: 337, y: 184), CGRect(x: 337, y: 284, width: 100, height: 16)),
    ])
    func aMovedFrameSnapsToTheGapBesideAnotherFrame(position: CGPoint, expected: CGPoint, gap: CGRect) {
        place([CGRect(x: 800, y: 1300, width: 100, height: 100), CGRect(x: 300, y: 300, width: 200, height: 200)])
        beginDrag(.move)

        editor.drag(by: CGSize(width: position.x - 800, height: position.y - 1300), snapDistance: 5)

        #expect(rect().origin == expected)
        #expect(editor.snapGuides == [.gap(gap)])
    }

    @Test func framesThatAreNotBesideEachOtherHaveNoGap() {
        place([CGRect(x: 800, y: 1300, width: 100, height: 100), CGRect(x: 300, y: 300, width: 200, height: 200)])
        beginDrag(.move)

        editor.drag(by: CGSize(width: 518 - 800, height: 0), snapDistance: 5)

        #expect(rect().minX == 518)
        #expect(editor.snapGuides.isEmpty)
    }

    @Test func theNearestTargetWins() {
        place([CGRect(x: 800, y: 1300, width: 100, height: 100), CGRect(x: 76, y: 300, width: 200, height: 200)])
        beginDrag(.move)

        editor.drag(by: CGSize(width: 71 - 800, height: 0), snapDistance: 10)
        #expect(rect().minX == 68)

        editor.drag(by: CGSize(width: 73 - 800, height: 0), snapDistance: 10)
        #expect(rect().minX == 76)
    }

    @Test func betweenTwoEquallyNearTargetsTheMarginWins() {
        place([CGRect(x: 800, y: 1300, width: 100, height: 100), CGRect(x: 76, y: 300, width: 200, height: 200)])
        beginDrag(.move)

        editor.drag(by: CGSize(width: 72 - 800, height: 0), snapDistance: 10)

        #expect(rect().minX == 68)
    }

    @Test func snappingReachesExactlyAsFarAsTheSnapDistance() {
        place([CGRect(x: 200, y: 200, width: 200, height: 200)])
        beginDrag(.move)

        editor.drag(by: CGSize(width: 80 - 200, height: 0), snapDistance: 12)
        #expect(rect().minX == 68)

        editor.drag(by: CGSize(width: 80 - 200, height: 0), snapDistance: 11)
        #expect(rect().minX == 80)
    }

    @Test func snappingCanBeTurnedOffAndOnDuringADrag() {
        place([CGRect(x: 200, y: 200, width: 200, height: 200)])
        beginDrag(.move)
        let translation = CGSize(width: -128, height: 100)

        editor.drag(by: translation, snapDistance: 10)
        #expect(rect().minX == 68)
        editor.drag(by: translation)
        #expect(rect().minX == 72)
        #expect(editor.snapGuides.isEmpty)
        editor.drag(by: translation, snapDistance: 10)
        #expect(rect().minX == 68)
        #expect(editor.snapGuides == [.verticalLine(x: 68)])
    }

    @Test func severalFramesSnapAsOneBlock() {
        place([
            CGRect(x: 200, y: 400, width: 100, height: 100), CGRect(x: 350, y: 550, width: 150, height: 100),
        ])
        beginDrag(.move, frames: [0, 1])

        // The left frame alone would reach the page center, and each frame the other's edges.
        editor.drag(by: CGSize(width: 508, height: 0), snapDistance: 10)

        #expect(rect(0) == CGRect(x: 712, y: 400, width: 100, height: 100))
        #expect(rect(1) == CGRect(x: 862, y: 550, width: 150, height: 100))
        #expect(editor.snapGuides == [.verticalLine(x: 1012)])
    }

    @Test func guidesShowEverythingThatIsMetAndVanishAfterTheDrag() {
        beginDrag(.move, frames: [1])

        editor.drag(by: CGSize(width: 4, height: -3), snapDistance: 10)

        #expect(rect(1) == CGRect(x: 68, y: 668, width: 944, height: 584))
        #expect(editor.snapGuides == [
            .verticalLine(x: 68), .verticalLine(x: 1012), .verticalLine(x: 540),
            .horizontalLine(y: 960),
            .gap(CGRect(x: 68, y: 652, width: 944, height: 16)), .gap(CGRect(x: 68, y: 1252, width: 944, height: 16)),
        ])
        editor.endDrag()
        #expect(editor.snapGuides.isEmpty)
    }

    @Test func undoDuringADragRemovesTheGuides() {
        beginDrag(.move, frames: [1])
        editor.drag(by: CGSize(width: 0, height: 300), snapDistance: 10)

        editor.undo()

        #expect(editor.snapGuides.isEmpty)
    }

    @Test(arguments: [
        (FrameHandle.left, CGSize(width: -130, height: 3), CGRect(x: 68, y: 200, width: 332, height: 200)),
        (.right, CGSize(width: 144, height: 3), CGRect(x: 200, y: 200, width: 340, height: 200)),
        (.top, CGSize(width: 3, height: -130), CGRect(x: 200, y: 68, width: 200, height: 332)),
        (.bottom, CGSize(width: 3, height: 690), CGRect(x: 200, y: 200, width: 200, height: 884)),
    ])
    func aResizedEdgeSnapsAlongItsOwnAxis(handle: FrameHandle, translation: CGSize, expected: CGRect) {
        place([CGRect(x: 200, y: 200, width: 200, height: 200), CGRect(x: 150, y: 1100, width: 717, height: 300)])
        beginDrag(.resize(handle))

        editor.drag(by: translation, snapDistance: 10)

        #expect(rect() == expected)
        #expect(editor.snapGuides.count == 1)
    }

    @Test(arguments: [
        (FrameHandle.bottomRight, CGRect(x: 300, y: 300, width: 712, height: 356)),
        (.topRight, CGRect(x: 300, y: 44, width: 712, height: 356)),
        (.bottomLeft, CGRect(x: 68, y: 300, width: 432, height: 216)),
        (.topLeft, CGRect(x: 68, y: 184, width: 432, height: 216)),
    ])
    func aResizedCornerSnapsOneAxisAndKeepsTheShape(handle: FrameHandle, expected: CGRect) {
        place([CGRect(x: 300, y: 300, width: 200, height: 100)])
        beginDrag(.resize(handle))
        let corner = handle.position
        let growth = expected.width - 200 - 6

        editor.drag(
            by: CGSize(width: (2 * corner.x - 1) * growth, height: (2 * corner.y - 1) * growth / 2), snapDistance: 10)

        let rect = rect()
        #expect(abs(rect.minX - expected.minX) < 0.001 && abs(rect.minY - expected.minY) < 0.001)
        #expect(abs(rect.width - expected.width) < 0.001 && abs(rect.height - expected.height) < 0.001)
        #expect(editor.snapGuides == [.verticalLine(x: corner.x == 1 ? 1012 : 68)])
    }

    @Test func aSnappingCornerNeverJumpsFurtherThanTheSnapDistance() {
        place([CGRect(x: 300, y: 300, width: 100, height: 1000)])
        beginDrag(.resize(.bottomRight))

        // The right edge is 5 from the page center, but reaching it would move the bottom edge by 50.
        editor.drag(by: CGSize(width: 135, height: 1350), snapDistance: 10)

        #expect(abs(rect().maxX - 535) < 0.001)
        #expect(editor.snapGuides.isEmpty)
    }

    @Test func snappingNeverMakesAFrameTooSmall() {
        place([CGRect(x: 200, y: 200, width: 200, height: 200), CGRect(x: 215, y: 900, width: 40, height: 100)])
        beginDrag(.resize(.right))

        editor.drag(by: CGSize(width: -190, height: 0), snapDistance: 10)

        #expect(rect() == CGRect(x: 200, y: 200, width: 60, height: 200))
        #expect(editor.snapGuides.isEmpty)
    }

    @Test func aFrameOutsideThePageIsNoTarget() {
        place([CGRect(x: 200, y: 200, width: 200, height: 200), CGRect(x: 303, y: -500, width: 100, height: 100)])
        beginDrag(.move)

        editor.drag(by: CGSize(width: 100, height: 0), snapDistance: 10)

        #expect(rect().minX == 300)
    }

    @Test func aSnappedDragIsOneUndoStep() {
        let before = editor.project
        beginDrag(.move)
        for step in 1...20 { editor.drag(by: CGSize(width: -step * 5, height: 0), snapDistance: 10) }
        editor.endDrag()

        editor.undo()

        #expect(editor.project == before)
        #expect(!editor.canUndo)
    }
}
