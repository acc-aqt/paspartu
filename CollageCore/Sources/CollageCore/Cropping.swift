import CoreGraphics

/// What the user is doing to the media in crop mode. Each one is a single undo step from beginning to end.
public enum CropGesture: Sendable {
    case drag, scroll, pinch
}

struct ActiveCropGesture {
    let kind: CropGesture
    /// The part of the drag that is already applied.
    var translation = CGSize.zero
}

/// Crop mode. Moving and zooming apply only while their gesture is active, so what is left of a gesture after an undo
/// changes nothing.
extension Editor {
    /// Does nothing for an empty frame.
    public func beginCropping(_ id: Frame.ID) {
        guard id != croppingFrame, project.frames.contains(where: { $0.id == id && $0.media != nil }) else { return }
        endGestures()
        select([id])
        croppingFrame = id
    }

    public func endCropping() {
        guard croppingFrame != nil else { return }
        endCropGesture()
        croppingFrame = nil
    }

    public func beginCropGesture(_ kind: CropGesture) {
        guard croppingFrame != nil else { return }
        endGestures()
        activeCropGesture = ActiveCropGesture(kind: kind)
        beginStep()
    }

    /// Does nothing if another gesture has taken over.
    public func endCropGesture(_ kind: CropGesture) {
        if activeCropGesture?.kind == kind { endCropGesture() }
    }

    /// `translation` is the whole distance since the drag began, in page pixels.
    public func dragMedia(by translation: CGSize) {
        guard let croppingFrame, let drag = activeCropGesture, drag.kind == .drag else { return }
        activeCropGesture?.translation = translation
        // Applied piece by piece, so that the media turns back at once after the pointer went past its edge.
        perform(.moveMedia(in: croppingFrame, by: CGSize(
            width: translation.width - drag.translation.width, height: translation.height - drag.translation.height)))
    }

    /// `factor` is the change since the last call, and `point` is the pointer's position in page pixels.
    public func zoomMedia(by factor: CGFloat, around point: CGPoint, during gesture: CropGesture) {
        guard let croppingFrame, activeCropGesture?.kind == gesture else { return }
        perform(.zoomMedia(in: croppingFrame, by: factor, around: point))
    }

    /// Finishes whatever the pointer is doing, so that a command starts its own undo step.
    public func endGestures() {
        endDrag()
        endCropGesture()
        endTrimming()
    }

    private func endCropGesture() {
        guard activeCropGesture != nil else { return }
        activeCropGesture = nil
        endStep()
    }
}

extension Project {
    /// A page of the size of `area` that shows all of a frame's media, where its crop puts it. `area` is in page
    /// pixels. The editor uses it to show the hidden parts while cropping.
    public func showingWholeMedia(of id: Frame.ID, in area: CGRect) -> Project? {
        guard var frame = frames.first(where: { $0.id == id }), let media = frame.media else { return nil }
        frame.rect = frame.crop.mediaRect(for: media.pixelSize, in: frame.rect)
            .offsetBy(dx: -area.minX, dy: -area.minY)
        let rotation = frame.crop.rotation
        frame.crop = Crop()
        frame.crop.rotation = rotation
        var project = self
        project.pageSize = area.size
        project.frames = [frame]
        return project
    }
}
