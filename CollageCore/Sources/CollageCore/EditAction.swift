import CoreGraphics

/// Every change to a project. `Editor.perform` is the only place that applies them.
public enum EditAction: Sendable {
    /// Follows the drop rules of `Project.add`.
    case addMedia([Media], onto: ImportTarget)
    /// Arranges the frames once and centers their crops. `Project.mediaLost(by:)` tells what this removes.
    case applyLayout(Layout)
    case setFrameRects([Frame.ID: CGRect])
    /// Fits the rows to the margin and gap. Changes nothing unless `Project.canTidy`.
    case tidy
    /// Also arranges the frames like `tidy`, unless the page can't be read as rows.
    case setSpacing(PageSpacing, to: CGFloat)
    case setBackground(PageColor)
    /// Adds copies in front of all frames, slightly offset.
    case duplicateFrames(Set<Frame.ID>)
    case deleteFrames(Set<Frame.ID>)
    /// Keeps the order of these frames among themselves.
    case restackFrames(Set<Frame.ID>, StackingMove)
}

extension Project {
    mutating func apply(_ action: EditAction) {
        switch action {
        case .addMedia(let media, let target):
            add(media, onto: target)
        case .applyLayout(let layout):
            apply(layout)
        case .setFrameRects(let rects):
            setFrameRects(rects)
        case .tidy:
            if let tidiedRects { setFrameRects(tidiedRects) }
        case .setSpacing(let spacing, let value):
            setSpacing(spacing, to: value)
        case .setBackground(let color):
            background = color
        case .duplicateFrames(let ids):
            frames += frames.filter { ids.contains($0.id) }.map { $0.duplicate() }
        case .deleteFrames(let ids):
            frames.removeAll { ids.contains($0.id) }
        case .restackFrames(let ids, let move):
            frames = move.applied(to: frames, moving: ids)
        }
    }

    mutating func setFrameRects(_ rects: [Frame.ID: CGRect]) {
        for (id, rect) in rects {
            updateFrame(id) { $0.rect = rect }
        }
    }

    mutating func updateFrame(_ id: Frame.ID, _ change: (inout Frame) -> Void) {
        guard let index = frames.firstIndex(where: { $0.id == id }) else { return }
        change(&frames[index])
    }
}
