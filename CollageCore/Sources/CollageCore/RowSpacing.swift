import CoreGraphics

/// A row of frames, by relative size: only the proportions between rows, and between widths in a row, matter.
struct FrameRow {
    var height: CGFloat
    var widths: [CGFloat]
}

/// Fits rows of frames to the page, with exact margins and gaps. This is the only spacing calculation.
struct RowSpacing {
    let pageSize: CGSize
    let margin: CGFloat
    let gap: CGFloat

    /// The frames of each row, from left to right. With a whole margin and gap they land on whole pixels, so equal
    /// frames can differ by 1 px.
    func rects(for rows: [FrameRow]) -> [[CGRect]] {
        let rowSpans = spans(for: rows.map(\.height), in: pageSize.height)
        return zip(rows, rowSpans).map { row, vertical in
            spans(for: row.widths, in: pageSize.width).map { horizontal in
                CGRect(x: horizontal.start, y: vertical.start, width: horizontal.length, height: vertical.length)
            }
        }
    }

    private struct Span {
        let start: CGFloat
        let length: CGFloat
    }

    /// Rounds the shared boundaries instead of each length, so that rounding does not add up.
    private func spans(for weights: [CGFloat], in pageLength: CGFloat) -> [Span] {
        let available = pageLength - 2 * margin - CGFloat(weights.count - 1) * gap
        let totalWeight = weights.reduce(0, +)
        var spans: [Span] = []
        var usedWeight: CGFloat = 0
        var usedLength: CGFloat = 0
        for (index, weight) in weights.enumerated() {
            usedWeight += weight
            let isLast = index == weights.count - 1
            let end = isLast ? available : (available * usedWeight / totalWeight).rounded()
            spans.append(Span(start: margin + usedLength + CGFloat(index) * gap, length: end - usedLength))
            usedLength = end
        }
        return spans
    }
}
