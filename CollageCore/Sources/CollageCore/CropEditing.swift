import CoreGraphics

/// Every result holds the focus that is really visible, so reversing at an edge moves the media at once.
extension Crop {
    /// Enough to pick a detail from a large photo. Beyond this, media would only become blurry.
    static let maximumZoom: CGFloat = 8

    func moved(by translation: CGSize, mediaSize: CGSize, frame: CGRect) -> Crop {
        let rect = mediaRect(for: mediaSize, in: frame).offsetBy(dx: translation.width, dy: translation.height)
        return with(zoom: zoom, mediaRect: rect, mediaSize: mediaSize, frame: frame)
    }

    /// Keeps the part of the media at `point` where it is, as far as the media's edges allow.
    func zoomed(by factor: CGFloat, around point: CGPoint, mediaSize: CGSize, frame: CGRect) -> Crop {
        let newZoom = min(max(zoom * factor, 1), Self.maximumZoom)
        let growth = newZoom / zoom
        let old = mediaRect(for: mediaSize, in: frame)
        let rect = CGRect(
            x: point.x - (point.x - old.minX) * growth, y: point.y - (point.y - old.minY) * growth,
            width: old.width * growth, height: old.height * growth)
        return with(zoom: newZoom, mediaRect: rect, mediaSize: mediaSize, frame: frame)
    }

    private func with(zoom: CGFloat, mediaRect rect: CGRect, mediaSize: CGSize, frame: CGRect) -> Crop {
        var crop = self
        crop.zoom = zoom
        crop.focus = focus(ofMediaAt: rect, in: frame)
        let coveringRect = crop.mediaRect(for: mediaSize, in: frame)
        // Rounding errors alone are not a change, and must not become an undo step.
        if coveringRect.isClose(to: mediaRect(for: mediaSize, in: frame)) { return self }
        crop.focus = focus(ofMediaAt: coveringRect, in: frame)
        return crop
    }

    private func focus(ofMediaAt rect: CGRect, in frame: CGRect) -> CGPoint {
        let center = CGPoint(x: (frame.midX - rect.minX) / rect.width, y: (frame.midY - rect.minY) / rect.height)
        return rotation.inverse.position(of: center)
    }
}

private extension CGRect {
    func isClose(to other: CGRect) -> Bool {
        let tolerance: CGFloat = 1e-6
        return abs(minX - other.minX) < tolerance && abs(minY - other.minY) < tolerance
            && abs(width - other.width) < tolerance && abs(height - other.height) < tolerance
    }
}
