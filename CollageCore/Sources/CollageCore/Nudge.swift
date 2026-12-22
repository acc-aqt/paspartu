import CoreGraphics

extension Editor {
    /// Moves the selected frames without snapping. Every key press is one undo step, together with the repeats that
    /// follow while the key is held. Cropping leaves the frame where it is.
    public func nudgeSelection(by distance: CGSize, isRepeat: Bool = false) {
        guard croppingFrame == nil else { return }
        endDrag()
        let selected = project.frames.filter { selection.contains($0.id) }
        guard !selected.isEmpty else { return }
        let rects = selected.map { ($0.id, $0.rect.offsetBy(dx: distance.width, dy: distance.height)) }
        let action = EditAction.setFrameRects(Dictionary(uniqueKeysWithValues: rects))
        perform([action], joiningLastStep: isRepeat && project == lastNudge && !canRedo)
        lastNudge = project
    }
}
