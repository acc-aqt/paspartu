import CoreGraphics

extension Editor {
    /// Moves the selected frames without snapping. Every key press is one undo step, together with the repeats that
    /// follow while the key is held. Cropping leaves the frame where it is.
    public func nudgeSelection(by distance: CGSize, isRepeat: Bool = false) {
        guard croppingFrame == nil else { return }
        let selected = selectedFrames
        guard !selected.isEmpty else { return }
        let rects = selected.map { ($0.id, $0.rect.offsetBy(dx: distance.width, dy: distance.height)) }
        let step = continuedStep(isRepeat ? nudgeStep : nil)
        nudgeStep = step
        perform(.setFrameRects(Dictionary(uniqueKeysWithValues: rects)), in: step)
    }
}
