import CoreGraphics

extension Editor {
    /// Selects these frames and no others. Selecting is not an undo step. Crop mode ends unless its frame is still the
    /// only one selected and still has media.
    public func select(_ frames: Set<Frame.ID>) {
        selection = frames.intersection(project.frames.map(\.id))
        guard let croppingFrame else { return }
        let hasMedia = project.frame(withID: croppingFrame)?.media != nil
        if selection != [croppingFrame] || !hasMedia { endCropping() }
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

    /// The selected frame if it is the only one.
    public var singleSelectedFrame: Frame? {
        selection.count == 1 ? selection.first.flatMap(project.frame(withID:)) : nil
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
        let existing = Set(project.frames.map(\.id))
        perform(.duplicateFrames(selection))
        let copies = Set(project.frames.map(\.id)).subtracting(existing)
        if !copies.isEmpty { select(copies) }
    }

    public func deleteSelection() {
        perform(.deleteFrames(selection))
    }

    public var canRotateSelection: Bool {
        project.frames.contains { selection.contains($0.id) && $0.media != nil }
    }

    public func rotateSelection(_ direction: RotationDirection) {
        perform(.rotateMedia(in: selection, direction))
    }

    public func moveSelection(_ move: StackingMove) {
        perform(.restackFrames(selection, move))
    }
}
