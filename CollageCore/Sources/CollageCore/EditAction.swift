import CoreGraphics

/// Every change to a project. `Editor.perform` is the only place that applies them.
public enum EditAction: Sendable {
    /// Fills an empty frame or replaces its media. The frame keeps its position and size, and the crop is centered.
    case placeMedia(Media, in: Frame.ID)
    case setFrameRects([Frame.ID: CGRect])
    /// Adds copies in front of all frames, slightly offset.
    case duplicateFrames(Set<Frame.ID>)
    case deleteFrames(Set<Frame.ID>)
    /// Keeps the order of these frames among themselves.
    case restackFrames(Set<Frame.ID>, StackingMove)
}

extension Project {
    mutating func apply(_ action: EditAction) {
        switch action {
        case .placeMedia(let media, let frameID):
            updateFrame(frameID) { frame in
                frame.media = media
                frame.crop = Crop()
            }
        case .setFrameRects(let rects):
            for (id, rect) in rects {
                updateFrame(id) { $0.rect = rect }
            }
        case .duplicateFrames(let ids):
            frames += frames.filter { ids.contains($0.id) }.map { $0.duplicate() }
        case .deleteFrames(let ids):
            frames.removeAll { ids.contains($0.id) }
        case .restackFrames(let ids, let move):
            frames = move.applied(to: frames, moving: ids)
        }
    }

    private mutating func updateFrame(_ id: Frame.ID, _ change: (inout Frame) -> Void) {
        guard let index = frames.firstIndex(where: { $0.id == id }) else { return }
        change(&frames[index])
    }
}
