import CollageCore
import CoreGraphics
import Testing

@Suite struct CropTests {
    let frame = CGRect(x: 100, y: 200, width: 400, height: 200)

    @Test func centeredMediaCoversTheFrameAndKeepsItsShape() {
        #expect(Crop().mediaRect(for: CGSize(width: 100, height: 100), in: frame)
            == CGRect(x: 100, y: 100, width: 400, height: 400))
        #expect(Crop().mediaRect(for: CGSize(width: 800, height: 200), in: frame)
            == CGRect(x: -100, y: 200, width: 800, height: 200))
    }

    @Test func zoomEnlargesTheMediaAroundTheFocus() {
        var crop = Crop()
        crop.zoom = 2
        crop.focus = CGPoint(x: 0.25, y: 0.5)

        #expect(crop.mediaRect(for: CGSize(width: 400, height: 200), in: frame)
            == CGRect(x: 100, y: 100, width: 800, height: 400))
    }

    @Test(arguments: [
        (CGPoint(x: 0, y: 0), CGRect(x: 100, y: 200, width: 400, height: 400)),
        (CGPoint(x: 1, y: 1), CGRect(x: 100, y: 0, width: 400, height: 400)),
    ])
    func aFocusNearAnEdgeNeverUncoversTheFrame(focus: CGPoint, expected: CGRect) {
        var crop = Crop()
        crop.focus = focus

        #expect(crop.mediaRect(for: CGSize(width: 100, height: 100), in: frame) == expected)
    }

    @Test func zoomBelowOneStillCoversTheFrame() {
        var crop = Crop()
        crop.zoom = 0.5

        #expect(crop.mediaRect(for: CGSize(width: 400, height: 200), in: frame) == frame)
    }
}
