import CoreGraphics
import Foundation

/// Every change to a project. `Editor.perform` is the only place that applies them.
public enum EditAction: Sendable {
    /// Follows the drop rules of `Project.add`. `fileCount` also counts the files that failed.
    case addMedia([Media], fileCount: Int, onto: ImportTarget)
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
    /// Turns media by 90 degrees inside its frame.
    case rotateMedia(in: Set<Frame.ID>, RotationDirection)
    /// In page pixels. The media stops where the frame would become uncovered.
    case moveMedia(in: Frame.ID, by: CGSize)
    /// `around` is the point on the page where the media stays in place.
    case zoomMedia(in: Frame.ID, by: CGFloat, around: CGPoint)
    case setMuted(Frame.ID, Bool)
    /// From 0 to 1, in steps of 1 %.
    case setVolume(Frame.ID, Double)
    /// Keeps the order of these frames among themselves.
    case restackFrames(Set<Frame.ID>, StackingMove)
    /// In seconds from the beginning of the clip. The point stops half a second before the other one.
    case trimClip(in: Frame.ID, TrimEdge, to: TimeInterval)
    case setEndBehavior(of: Frame.ID, EndBehavior)
    /// In seconds, within `Project.durationOverrideRange`. Nil makes it automatic again.
    case setDuration(TimeInterval?)
}

extension Project {
    mutating func apply(_ action: EditAction) {
        switch action {
        case .addMedia(let media, let fileCount, let target):
            add(media, fileCount: fileCount, onto: target)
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
        case .rotateMedia(let ids, let direction):
            for id in ids {
                updateCrop(of: id) { crop, _, _ in crop.rotation = crop.rotation.turned(direction) }
            }
        case .moveMedia(let id, let translation):
            updateCrop(of: id) { $0 = $0.moved(by: translation, mediaSize: $1, frame: $2) }
        case .zoomMedia(let id, let factor, let point):
            updateCrop(of: id) { $0 = $0.zoomed(by: factor, around: point, mediaSize: $1, frame: $2) }
        case .setMuted(let id, let isMuted):
            updateFrame(id) { $0.media?.clip?.isMuted = isMuted }
        case .setVolume(let id, let volume):
            updateFrame(id) { $0.media?.clip?.volume = min(max((volume * 100).rounded() / 100, 0), 1) }
        case .restackFrames(let ids, let move):
            frames = move.applied(to: frames, moving: ids)
        case .trimClip(let id, let edge, let seconds):
            updateFrame(id) { $0.media?.clip?.trim(edge, to: seconds) }
        case .setEndBehavior(let id, let endBehavior):
            updateFrame(id) { $0.media?.clip?.endBehavior = endBehavior }
        case .setDuration(let seconds):
            setDuration(seconds)
        }
        removeDurationOverrideWithoutClips()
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

    /// Hands over the crop, the media's size and the frame's rectangle. An empty frame has nothing to crop.
    private mutating func updateCrop(of id: Frame.ID, _ change: (inout Crop, CGSize, CGRect) -> Void) {
        updateFrame(id) { frame in
            guard let media = frame.media else { return }
            change(&frame.crop, media.pixelSize, frame.rect)
        }
    }
}
