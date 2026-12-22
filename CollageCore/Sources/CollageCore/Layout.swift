import CoreGraphics

public enum Layout: String, CaseIterable, Codable, Sendable {
    case stackOf2, stackOf3, stackOf4, grid2x2, wideAboveTwo, twoAboveWide

    private var framesPerRow: [Int] {
        switch self {
        case .stackOf2: [1, 1]
        case .stackOf3: [1, 1, 1]
        case .stackOf4: [1, 1, 1, 1]
        case .grid2x2: [2, 2]
        case .wideAboveTwo: [1, 2]
        case .twoAboveWide: [2, 1]
        }
    }

    var frameCount: Int { framesPerRow.reduce(0, +) }

    /// Equal rows of equal frames.
    var rows: [FrameRow] {
        framesPerRow.map { FrameRow(height: 1, widths: Array(repeating: 1, count: $0)) }
    }

    /// From top to bottom, and from left to right within a row.
    public func frameRects(pageSize: CGSize, margin: CGFloat, gap: CGFloat) -> [CGRect] {
        RowSpacing(pageSize: pageSize, margin: margin, gap: gap).rects(for: rows).flatMap(\.self)
    }
}

extension Project {
    /// The media that has no frame in a layout, from top to bottom. Empty if switching removes nothing.
    public func mediaLost(by layout: Layout) -> [Media] {
        framesToArrange(in: layout).dropFirst(layout.frameCount).compactMap(\.media)
    }

    var layoutRects: [CGRect] {
        layout.frameRects(pageSize: pageSize, margin: margin, gap: gap)
    }

    /// Media keeps its order on the page, as the user sees it, whatever the stacking order is.
    mutating func apply(_ newLayout: Layout) {
        let arranged = framesToArrange(in: newLayout)
        layout = newLayout
        frames = layoutRects.enumerated().map { index, rect in
            guard index < arranged.count else { return Frame(rect: rect) }
            var frame = arranged[index]
            frame.rect = rect
            frame.crop.center()
            return frame
        }
    }

    /// In reading order. Empty frames give way to media, the last ones first, but otherwise keep their place.
    private func framesToArrange(in layout: Layout) -> [Frame] {
        var arranged = framesInReadingOrder
        while arranged.count > layout.frameCount, let empty = arranged.lastIndex(where: { $0.media == nil }) {
            arranged.remove(at: empty)
        }
        return arranged
    }

    /// From top to bottom, and from left to right for frames that lie side by side.
    var framesInReadingOrder: [Frame] {
        var remaining = frames
        var ordered: [Frame] = []
        while let top = remaining.min(by: { ($0.rect.minY, $0.rect.minX) < ($1.rect.minY, $1.rect.minX) }) {
            let row = remaining.filter { $0.id == top.id || $0.rect.isBeside(top.rect) }
            ordered += row.sorted { ($0.rect.minX, $0.rect.minY) < ($1.rect.minX, $1.rect.minY) }
            remaining.removeAll { frame in row.contains { $0.id == frame.id } }
        }
        return ordered
    }
}

private extension CGRect {
    /// Whether each center is level with some part of the other rectangle.
    func isBeside(_ other: CGRect) -> Bool {
        (minY...maxY).contains(other.midY) && (other.minY...other.maxY).contains(midY)
    }
}
