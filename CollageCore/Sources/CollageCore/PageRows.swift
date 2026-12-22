import CoreGraphics

/// The frames of a page read as rows of one or two, with their proportions. Tidy and the margin and gap sliders
/// arrange these rows again.
struct PageRows {
    /// From top to bottom, and from left to right within a row.
    private let frames: [[Frame.ID]]
    private let proportions: [FrameRow]

    /// Nil when the page can't be read as rows: it has no frames, a frame has several others beside it, or two frames
    /// cover each other by more than half in both directions.
    init?(_ project: Project) {
        guard !project.frames.isEmpty, let rows = Self.rows(of: project.frames) else { return nil }
        frames = rows.map { $0.map(\.id) }
        // The frames of a layout can differ by 1 px although they are meant to be equal.
        let isLayout = rows.joined().map(\.rect) == project.layoutRects
        proportions = isLayout ? project.layout.rows : rows.map(Self.proportions)
    }

    /// Nil when a frame would have no room left.
    func rects(with spacing: RowSpacing) -> [Frame.ID: CGRect]? {
        let rects = spacing.rects(for: proportions).joined()
        guard rects.allSatisfy({ $0.size.width >= 1 && $0.size.height >= 1 }) else { return nil }
        return Dictionary(uniqueKeysWithValues: zip(frames.joined(), rects))
    }

    private static func rows(of frames: [Frame]) -> [[Frame]]? {
        var rows: [[Frame]] = []
        for frame in frames {
            let neighbors = frames.filter { $0.id != frame.id && $0.rect.shares(.y, with: frame.rect) }
            guard neighbors.count <= 1, !neighbors.contains(where: { $0.rect.shares(.x, with: frame.rect) }) else {
                return nil
            }
            let isInEarlierRow = rows.joined().contains { $0.id == frame.id }
            if !isInEarlierRow { rows.append(([frame] + neighbors).sorted { $0.rect.midX < $1.rect.midX }) }
        }
        return rows.sorted { averageCenter(of: $0) < averageCenter(of: $1) }
    }

    private static func averageCenter(of row: [Frame]) -> CGFloat {
        row.map(\.rect.midY).reduce(0, +) / CGFloat(row.count)
    }

    /// The average height, so that making either frame of a row higher or lower counts.
    private static func proportions(of row: [Frame]) -> FrameRow {
        FrameRow(
            height: row.map(\.rect.height).reduce(0, +) / CGFloat(row.count), widths: row.map(\.rect.width))
    }
}

private extension CGRect {
    /// Whether the two overlap along an axis by more than half of the shorter one. Frames that share the y axis are
    /// side by side; otherwise one is above the other.
    func shares(_ axis: PageAxis, with other: CGRect) -> Bool {
        let start = max(position(of: .start, along: axis), other.position(of: .start, along: axis))
        let end = min(position(of: .end, along: axis), other.position(of: .end, along: axis))
        let shorter = axis == .x ? min(width, other.width) : min(height, other.height)
        return end - start > shorter / 2
    }
}

extension Project {
    /// Whether the page can be read as rows that fit the margin and gap.
    public var canTidy: Bool { tidiedRects != nil }

    var tidiedRects: [Frame.ID: CGRect]? {
        PageRows(self)?.rects(with: rowSpacing)
    }
}
