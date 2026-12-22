import CoreGraphics

public enum FrameAlignment: CaseIterable, Sendable {
    case left, center, right, top, middle, bottom

    fileprivate var axis: PageAxis {
        switch self {
        case .left, .center, .right: .x
        case .top, .middle, .bottom: .y
        }
    }

    fileprivate var anchor: SnapAnchor {
        switch self {
        case .left, .top: .start
        case .center, .middle: .center
        case .right, .bottom: .end
        }
    }
}

extension Editor {
    /// Several frames line up within the rectangle around them. A single one lines up with the page margins, or with
    /// the page center.
    public func alignSelection(_ alignment: FrameAlignment) {
        endGestures()
        let selected = selectedFrames
        guard let first = selected.first else { return }
        let page = CGRect(origin: .zero, size: project.pageSize)
        let area = selected.count == 1
            ? page.insetBy(dx: project.margin, dy: project.margin)
            : selected.reduce(first.rect) { $0.union($1.rect) }
        perform(.setFrameRects(aligned(selected, alignment, in: area)))
    }

    private func aligned(_ frames: [Frame], _ alignment: FrameAlignment, in area: CGRect) -> [Frame.ID: CGRect] {
        let axis = alignment.axis
        let longest = frames.map { $0.rect.length(along: axis) }.max() ?? 0
        // The longest frame is centered first, so that rounding can't shift the frames when this is repeated.
        let centeredStart = (area.position(of: .center, along: axis) - longest / 2).rounded()

        return Dictionary(uniqueKeysWithValues: frames.map { frame in
            let length = frame.rect.length(along: axis)
            let start = switch alignment.anchor {
            case .start: area.position(of: .start, along: axis).rounded()
            case .center: (centeredStart + (longest - length) / 2).rounded()
            case .end: area.position(of: .end, along: axis).rounded() - length
            }
            return (frame.id, frame.rect.moved(to: start, along: axis))
        })
    }
}
