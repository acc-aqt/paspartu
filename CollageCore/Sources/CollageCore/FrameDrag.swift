import CoreGraphics

/// Moving or resizing the selected frames with the pointer.
public enum FrameDrag: Equatable, Sendable {
    case move
    /// Works on a single selected frame only.
    case resize(FrameHandle)
}

struct ActiveDrag {
    let kind: FrameDrag
    let startRects: [Frame.ID: CGRect]

    /// Always calculated from where the drag started, so that rounding, limits and snapping do not add up.
    func rects(translation: CGSize, snapping: Snapping?) -> [Frame.ID: CGRect] {
        switch kind {
        case .move:
            var offset = CGSize(width: translation.width.rounded(), height: translation.height.rounded())
            if let snapping {
                let moved = block(of: startRects).offsetBy(dx: offset.width, dy: offset.height)
                offset.width += snapping.shift(of: moved, anchors: SnapAnchor.allCases, along: .x) ?? 0
                offset.height += snapping.shift(of: moved, anchors: SnapAnchor.allCases, along: .y) ?? 0
            }
            return startRects.mapValues { $0.offsetBy(dx: offset.width, dy: offset.height) }
        case .resize(let handle):
            return startRects.mapValues { rect in
                let resized = rect.resized(by: handle, translation: translation)
                return snapping.map { resized.snapped(by: handle, to: $0) } ?? resized
            }
        }
    }

    func guides(for rects: [Frame.ID: CGRect], snapping: Snapping) -> [SnapGuide] {
        PageAxis.allCases.flatMap { axis in
            snapping.guides(for: block(of: rects), anchors: kind.anchors(along: axis), along: axis)
        }
    }

    /// Frames that move together snap as one rectangle around all of them.
    private func block(of rects: [Frame.ID: CGRect]) -> CGRect {
        rects.values.reduce(.null) { $0.union($1) }
    }
}

private extension FrameDrag {
    /// The lines that this drag moves.
    func anchors(along axis: PageAxis) -> [SnapAnchor] {
        switch self {
        case .move: SnapAnchor.allCases
        case .resize(let handle): handle.anchors(along: axis)
        }
    }
}

extension Editor {
    /// Everything until `endDrag` is one undo step.
    public func beginDrag(_ kind: FrameDrag) {
        endGestures()
        if case .resize = kind, selection.count != 1 { return }
        let selected = project.frames.filter { selection.contains($0.id) }
        activeDrag = ActiveDrag(
            kind: kind, startRects: Dictionary(uniqueKeysWithValues: selected.map { ($0.id, $0.rect) }))
        beginStep()
    }

    /// `translation` is the whole distance since the drag began. Edges and centers closer than `snapDistance` to
    /// something they can line up with snap to it. Both are in page pixels. Without a distance nothing snaps.
    public func drag(by translation: CGSize, snapDistance: CGFloat? = nil) {
        guard let activeDrag else { return }
        let snapping = snapDistance.map {
            Snapping(project: project, dragged: Set(activeDrag.startRects.keys), distance: $0)
        }
        let rects = activeDrag.rects(translation: translation, snapping: snapping)
        perform(.setFrameRects(rects))
        snapGuides = snapping.map { activeDrag.guides(for: rects, snapping: $0) } ?? []
    }

    /// Ends dragging frames or a slider.
    public func endDrag() {
        guard activeDrag != nil || spacingDrag != nil else { return }
        activeDrag = nil
        spacingDrag = nil
        snapGuides = []
        endStep()
    }
}
