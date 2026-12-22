import AVFoundation

extension MediaStore {
    /// A photo, or a clip at a time on the page.
    func picture(of media: Media, at time: TimeInterval = 0, longestSide: CGFloat) async throws -> CGImage {
        if media.clip != nil { return try await clipPicture(of: media, at: time, longestSide: longestSide) }
        return try await PhotoFile(url: url(for: media)).decode(longestSide: longestSide)
    }

    /// The page renderer draws it, so its colors match the page.
    private func clipPicture(of media: Media, at time: TimeInterval, longestSide: CGFloat) async throws -> CGImage {
        guard let clip = media.clip else { throw ImportError.unsupportedFormat }
        let project = Project(showingOnly: media)
        let rendition = try await Rendition.make(project, photos: [:], mediaStore: self, for: .export)
        let generator = AVAssetImageGenerator(asset: rendition.composition)
        generator.videoComposition = rendition.videoComposition
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        generator.maximumSize = CGSize(width: longestSide.rounded(.up), height: longestSide.rounded(.up))
        return try await generator.image(
            // The clip may be repeating on the page.
            at: project.videoFrameTime(at: time.truncatingRemainder(dividingBy: clip.duration))).image
    }
}

private extension Project {
    /// A page that is exactly as large as the media.
    init(showingOnly media: Media) {
        self.init()
        pageSize = media.pixelSize
        var frame = Frame(rect: CGRect(origin: .zero, size: media.pixelSize))
        frame.media = media
        frames = [frame]
    }
}
