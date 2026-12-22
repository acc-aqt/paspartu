import AVFoundation

extension MediaStore {
    /// A clip at the point where its trimmed part starts, or the last picture before the point where it ends.
    func trimPicture(of media: Media, at edge: TrimEdge, longestSide: CGFloat) async throws -> CGImage {
        guard let clip = media.clip else { throw ImportError.unsupportedFormat }
        var media = media
        media.clip?.endBehavior = .holdLastFrame
        let time = edge == .start ? 0 : clip.trimmedDuration + 1 / Double(Project.framesPerSecond)
        return try await picture(of: media, at: time, longestSide: longestSide)
    }

    /// A photo, or a clip at a time on the page.
    func picture(of media: Media, at time: TimeInterval = 0, longestSide: CGFloat) async throws -> CGImage {
        if media.clip != nil { return try await clipPicture(of: media, at: time, longestSide: longestSide) }
        return try await PhotoFile(url: url(for: media)).decode(longestSide: longestSide)
    }

    /// The page renderer draws it, so its colors match the page.
    private func clipPicture(of media: Media, at time: TimeInterval, longestSide: CGFloat) async throws -> CGImage {
        var project = Project(showingOnly: media, longestSide: longestSide)
        // Just long enough, so that the clip loops or holds its last frame like on the page.
        project.durationOverride = time + 1 / Double(Project.framesPerSecond)
        let rendition = try await Rendition.make(project, photos: [:], mediaStore: self, for: .export)
        return try await rendition.still(at: time)
    }
}

private extension Project {
    /// A page that the media fills. `AVAssetImageGenerator.maximumSize` would also make pictures smaller, but it
    /// garbles those of HDR clips.
    init(showingOnly media: Media, longestSide: CGFloat) {
        self.init()
        let scale = min(longestSide / max(media.pixelSize.width, media.pixelSize.height), 1)
        pageSize = CGSize(
            width: max((media.pixelSize.width * scale).rounded(), 1),
            height: max((media.pixelSize.height * scale).rounded(), 1))
        var frame = Frame(rect: CGRect(origin: .zero, size: pageSize))
        frame.media = media
        frames = [frame]
    }
}
