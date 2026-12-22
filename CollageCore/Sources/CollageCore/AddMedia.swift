import CoreGraphics

extension Project {
    /// No media has been added and no frame differs from the layout. Derived from the frames, so that it also holds
    /// after undo and after reopening.
    var isUntouched: Bool {
        frames.allSatisfy { $0.media == nil } && frames.map(\.rect) == layoutRects
    }

    /// Several files on an untouched page fill the matching stack. Otherwise the first one goes to the target frame,
    /// if there is one, and the others to the empty frames from top to bottom. What is left gets new frames on top.
    /// Only a single file replaces media, so `fileCount` includes files that arrived with the others but failed.
    mutating func add(_ media: [Media], fileCount: Int, onto target: ImportTarget) {
        var waiting = media[...]
        if media.count > 1, isUntouched {
            apply(Self.stack(for: media.count))
        } else if case .frame(let id) = target, let frame = frames.first(where: { $0.id == id }),
                  frame.media == nil || fileCount == 1, let first = waiting.popFirst() {
            place(first, in: id)
        }
        for frame in framesInReadingOrder where frame.media == nil {
            guard let next = waiting.popFirst() else { return }
            place(next, in: frame.id)
        }
        for next in waiting {
            var frame = Frame(rect: rectForNewFrame())
            frame.media = withStartingSettings(next, replacing: nil)
            frames.append(frame)
        }
    }

    private static func stack(for mediaCount: Int) -> Layout {
        switch mediaCount {
        case ...2: .stackOf2
        case 3: .stackOf3
        default: .stackOf4
        }
    }

    /// The frame keeps its position and size.
    private mutating func place(_ media: Media, in id: Frame.ID) {
        let media = withStartingSettings(media, replacing: frames.first { $0.id == id }?.media)
        updateFrame(id) { frame in
            frame.media = media
            frame.crop = Crop()
        }
    }

    /// A place of the layout that is free. If there is none, half of a place, so that the photo below stays visible
    /// and the edges still line up with the margin and gap. Once every half is taken, the next ones shift a little.
    private func rectForNewFrame() -> CGRect {
        let places = layoutRects
        if let free = places.first(where: { place in !frames.contains { $0.rect.intersects(place) } }) { return free }
        let halves = places.map(half)
        var shift: CGFloat = 0
        while true {
            let shifted = halves.map { $0.offsetBy(dx: -shift, dy: shift) }
            if let unused = shifted.first(where: { rect in !frames.contains { $0.rect == rect } }) { return unused }
            shift += 40
        }
    }

    /// The right half of a wide place, or the lower half of a tall one.
    private func half(of place: CGRect) -> CGRect {
        let isWide = place.width > place.height
        let width = isWide ? ((place.width - gap) / 2).rounded(.down) : place.width
        let height = isWide ? place.height : ((place.height - gap) / 2).rounded(.down)
        return CGRect(x: place.maxX - width, y: place.maxY - height, width: width, height: height)
    }
}
