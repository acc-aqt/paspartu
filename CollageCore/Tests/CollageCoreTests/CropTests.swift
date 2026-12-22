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

    /// The media is 100 x 200, so turned on its side it is as wide as the frame is.
    @Test(arguments: [
        (Rotation.none, CGRect(x: 100, y: -100, width: 400, height: 800)),
        (.clockwise, CGRect(x: 100, y: 200, width: 400, height: 200)),
        (.upsideDown, CGRect(x: 100, y: -100, width: 400, height: 800)),
        (.counterclockwise, CGRect(x: 100, y: 200, width: 400, height: 200)),
    ])
    func rotatedMediaCoversTheFrame(rotation: Rotation, expected: CGRect) {
        var crop = Crop()
        crop.rotation = rotation

        #expect(crop.mediaRect(for: CGSize(width: 100, height: 200), in: frame) == expected)
    }

    /// The focus is a quarter from the left and three eighths from the top of the upright media, at 800 x 800.
    @Test(arguments: [
        (Rotation.none, CGRect(x: 100, y: 0, width: 800, height: 800)),
        (.clockwise, CGRect(x: -200, y: 100, width: 800, height: 800)),
        (.upsideDown, CGRect(x: -300, y: -200, width: 800, height: 800)),
        (.counterclockwise, CGRect(x: 0, y: -300, width: 800, height: 800)),
    ])
    func rotatingKeepsTheFocusInTheCenter(rotation: Rotation, expected: CGRect) {
        var crop = Crop()
        crop.zoom = 2
        crop.focus = CGPoint(x: 0.25, y: 0.375)
        crop.rotation = rotation

        #expect(crop.mediaRect(for: CGSize(width: 100, height: 100), in: frame) == expected)
    }

    @Test(arguments: [
        (CGPoint(x: 0, y: 0), CGRect(x: -300, y: 200, width: 800, height: 1600)),
        (CGPoint(x: 1, y: 1), CGRect(x: 100, y: -1200, width: 800, height: 1600)),
    ])
    func rotatedMediaNeverUncoversTheFrame(focus: CGPoint, expected: CGRect) {
        var crop = Crop()
        crop.focus = focus
        crop.zoom = 2
        crop.rotation = .clockwise

        #expect(crop.mediaRect(for: CGSize(width: 200, height: 100), in: frame) == expected)
    }
}
