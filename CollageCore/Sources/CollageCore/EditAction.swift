/// Every change to a project. `Editor.perform` is the only place that applies them.
public enum EditAction: Sendable {
    /// Fills an empty frame or replaces its media. The frame keeps its position and size, and the crop is centered.
    case placeMedia(Media, in: Frame.ID)
}

extension Project {
    mutating func apply(_ action: EditAction) {
        switch action {
        case .placeMedia(let media, let frameID):
            let startsMuted = frames.first { $0.id == frameID }.map(startsMuted) ?? false
            updateFrame(frameID) { frame in
                var media = media
                media.clip?.isMuted = startsMuted
                frame.media = media
                frame.crop = Crop()
            }
        }
    }

    private mutating func updateFrame(_ id: Frame.ID, _ change: (inout Frame) -> Void) {
        guard let index = frames.firstIndex(where: { $0.id == id }) else { return }
        change(&frames[index])
    }
}
