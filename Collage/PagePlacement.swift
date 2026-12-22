import CoreGraphics

/// Where the page lies in the workspace, and how page pixels map to view points.
struct PagePlacement: Equatable {
    /// View points per page pixel.
    let scale: CGFloat
    /// The page in the workspace's coordinates.
    let rect: CGRect

    init(pageSize: CGSize, in area: CGRect) {
        scale = max(min(area.width / pageSize.width, area.height / pageSize.height), 0)
        let size = CGSize(width: pageSize.width * scale, height: pageSize.height * scale)
        rect = CGRect(
            x: (area.midX - size.width / 2).rounded(), y: (area.midY - size.height / 2).rounded(),
            width: size.width, height: size.height)
    }

    func pagePoint(_ point: CGPoint) -> CGPoint {
        CGPoint(x: (point.x - rect.minX) / scale, y: (point.y - rect.minY) / scale)
    }

    func pageDistance(_ distance: CGSize) -> CGSize {
        CGSize(width: distance.width / scale, height: distance.height / scale)
    }

    func pageLength(_ length: CGFloat) -> CGFloat {
        length / scale
    }

    func pageRect(_ rect: CGRect) -> CGRect {
        CGRect(origin: pagePoint(rect.origin), size: pageDistance(rect.size))
    }

    func viewPoint(_ point: CGPoint) -> CGPoint {
        CGPoint(x: rect.minX + point.x * scale, y: rect.minY + point.y * scale)
    }

    func viewRect(_ pageRect: CGRect) -> CGRect {
        CGRect(
            x: rect.minX + pageRect.minX * scale, y: rect.minY + pageRect.minY * scale,
            width: pageRect.width * scale, height: pageRect.height * scale)
    }
}
