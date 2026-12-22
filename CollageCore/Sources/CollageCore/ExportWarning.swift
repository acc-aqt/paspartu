public enum ExportKind: Sendable {
    case image
    case video
}

/// Something about the page that the user may want to change before an export. It doesn't prevent the export.
public enum ExportWarning: Hashable, Sendable {
    case emptyFrames(count: Int)
    /// Instagram may split the story.
    case longerThanOneStory
}

extension Project {
    /// Everything the export window warns about.
    public func exportWarnings(for kind: ExportKind) -> [ExportWarning] {
        let emptyFrameCount = frames.count { $0.media == nil }
        var warnings: [ExportWarning] = []
        if emptyFrameCount > 0 { warnings.append(.emptyFrames(count: emptyFrameCount)) }
        if kind == .video, isLongerThanOneStory { warnings.append(.longerThanOneStory) }
        return warnings
    }

    /// A page without any media would export as nothing but its background.
    public var hasMedia: Bool {
        frames.contains { $0.media != nil }
    }
}
