import CoreGraphics

extension Editor {
    /// Selects these frames and no others. Selecting is not an undo step.
    public func select(_ frames: Set<Frame.ID>) {
        selection = frames.intersection(project.frames.map(\.id))
    }

    public func selectAll() {
        select(Set(project.frames.map(\.id)))
    }

    /// The selection after a click on a frame. With Shift, a click adds or removes that frame.
    public func selectionAfterClick(on frame: Frame.ID, togglesFrame: Bool) -> Set<Frame.ID> {
        togglesFrame ? selection.symmetricDifference([frame]) : [frame]
    }

    /// Selects the frames that a rectangle on the page touches. Frames are clipped to the page, so only their visible
    /// part counts.
    public func select(framesIn rect: CGRect, addingTo others: Set<Frame.ID>) {
        let visible = rect.intersection(CGRect(origin: .zero, size: project.pageSize))
        let touched = project.frames.filter { $0.rect.intersects(visible) }.map(\.id)
        select(others.union(touched))
    }

    /// From back to front.
    var selectedFrames: [Frame] {
        project.frames.filter { selection.contains($0.id) }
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
}
