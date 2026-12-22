import CoreGraphics

extension Editor {
    /// Selects these frames and no others. Selecting is not an undo step. Crop mode ends unless its frame is still the
    /// only one selected and still has media.
    public func select(_ frames: Set<Frame.ID>) {
        selection = frames.intersection(project.frames.map(\.id))
        guard let croppingFrame else { return }
        let hasMedia = project.frames.contains { $0.id == croppingFrame && $0.media != nil }
        if selection != [croppingFrame] || !hasMedia { endCropping() }
    }

    /// The frame to use when the pointer is at a point in page pixels. Outside the page frames are clipped, so only
    /// selected ones, which show their outline there, can be found.
    public func frame(at point: CGPoint) -> Frame? {
        project.frame(at: point) ?? project.frames.last { selection.contains($0.id) && $0.rect.contains(point) }
    }

    /// Selects the copies.
    public func duplicateSelection() {
        endGestures()
        let existing = Set(project.frames.map(\.id))
        perform(.duplicateFrames(selection))
        let copies = Set(project.frames.map(\.id)).subtracting(existing)
        if !copies.isEmpty { select(copies) }
    }

    public func deleteSelection() {
        endGestures()
        perform(.deleteFrames(selection))
    }

    public var canRotateSelection: Bool {
        project.frames.contains { selection.contains($0.id) && $0.media != nil }
    }

    public func rotateSelection(_ direction: RotationDirection) {
        endGestures()
        perform(.rotateMedia(in: selection, direction))
    }

    public func moveSelection(_ move: StackingMove) {
        endGestures()
        perform(.restackFrames(selection, move))
    }
}
