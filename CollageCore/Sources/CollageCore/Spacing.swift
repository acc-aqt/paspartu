import CoreGraphics

/// The two distances the user can set. Changing one arranges the page like Tidy.
public enum PageSpacing: Sendable {
    case margin, gap

    /// In page pixels. Every layout still has large frames at the upper end.
    public var range: ClosedRange<CGFloat> {
        switch self {
        case .margin: 0...200
        case .gap: 0...100
        }
    }

    /// Whole pixels keep frame edges sharp.
    func allowed(_ value: CGFloat) -> CGFloat {
        min(max(value.rounded(), range.lowerBound), range.upperBound)
    }
}

extension Project {
    public func value(of spacing: PageSpacing) -> CGFloat {
        switch spacing {
        case .margin: margin
        case .gap: gap
        }
    }

    var rowSpacing: RowSpacing { RowSpacing(pageSize: pageSize, margin: margin, gap: gap) }

    mutating func setSpacing(_ spacing: PageSpacing, to requested: CGFloat) {
        let value = spacing.allowed(requested)
        guard value != self.value(of: spacing) else { return }
        let rows = PageRows(self)
        switch spacing {
        case .margin: margin = value
        case .gap: gap = value
        }
        if let rects = rows?.rects(with: rowSpacing) { setFrameRects(rects) }
    }
}

/// One drag of a slider.
struct SpacingDrag {
    let spacing: PageSpacing
    private let startValue: CGFloat
    private let startRects: [Frame.ID: CGRect]
    /// Nil when the page can't be read as rows. Then its frames stay where they are.
    private let rows: PageRows?

    init(_ spacing: PageSpacing, in project: Project) {
        self.spacing = spacing
        startValue = project.value(of: spacing)
        startRects = Dictionary(uniqueKeysWithValues: project.frames.map { ($0.id, $0.rect) })
        rows = PageRows(project)
    }

    /// Always calculated from where the drag started, so that rounding does not add up. At its starting value the
    /// slider changes nothing, so that a mere click does not tidy the page.
    func rects(for project: Project) -> [Frame.ID: CGRect] {
        if project.value(of: spacing) == startValue { return startRects }
        return rows?.rects(with: project.rowSpacing) ?? startRects
    }
}

extension Editor {
    /// Everything until `endDrag` is one undo step.
    public func beginDrag(_ spacing: PageSpacing) {
        endGestures()
        spacingDrag = SpacingDrag(spacing, in: project)
        beginStep()
    }

    public func drag(spacingTo value: CGFloat) {
        guard let drag = spacingDrag else { return }
        var changed = project
        changed.setSpacing(drag.spacing, to: value)
        perform([.setSpacing(drag.spacing, to: value), .setFrameRects(drag.rects(for: changed))])
    }
}
