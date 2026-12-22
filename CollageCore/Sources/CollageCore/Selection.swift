import CoreGraphics

extension Editor {
    /// Selects these frames and no others. Selecting is not an undo step.
    public func select(_ frames: Set<Frame.ID>) {
        selection = frames.intersection(project.frames.map(\.id))
    }

    /// The frame to use when the pointer is at a point in page pixels. Outside the page frames are clipped, so only
    /// selected ones, which show their outline there, can be found.
    public func frame(at point: CGPoint) -> Frame? {
        project.frame(at: point) ?? project.frames.last { selection.contains($0.id) && $0.rect.contains(point) }
    }

    /// Selects the copies.
    public func duplicateSelection() {
        endDrag()
        let existing = Set(project.frames.map(\.id))
        perform(.duplicateFrames(selection))
        let copies = Set(project.frames.map(\.id)).subtracting(existing)
        if !copies.isEmpty { select(copies) }
    }

    public func deleteSelection() {
        endDrag()
        perform(.deleteFrames(selection))
    }

    public func moveSelection(_ move: StackingMove) {
        endDrag()
        perform(.restackFrames(selection, move))
    }
}
