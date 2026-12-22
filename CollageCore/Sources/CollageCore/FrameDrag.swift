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

    /// Always calculated from where the drag started, so that rounding and limits do not add up.
    func rects(translation: CGSize) -> [Frame.ID: CGRect] {
        startRects.mapValues { rect in
            switch kind {
            case .move: rect.offsetBy(dx: translation.width.rounded(), dy: translation.height.rounded())
            case .resize(let handle): rect.resized(by: handle, translation: translation)
            }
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

    /// `translation` is the whole distance since the drag began, in page pixels.
    public func drag(by translation: CGSize) {
        guard let activeDrag else { return }
        perform(.setFrameRects(activeDrag.rects(translation: translation)))
    }

    public func endDrag() {
        guard activeDrag != nil else { return }
        activeDrag = nil
        endStep()
    }
}
