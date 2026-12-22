import AVFoundation
import ImageIO

/// A Live Photo is a still and a movie that share a content identifier. Only its still is used.
enum LivePhoto {
    /// Leaves out movies whose still is among the files too.
    @concurrent static func withoutMovies(_ files: [URL]) async -> [URL] {
        let clips = files.filter(ClipFile.isClip)
        guard !clips.isEmpty, clips.count < files.count else { return files }
        let stills = Set(files.filter { !ClipFile.isClip($0) }.compactMap(stillIdentifier))
        guard !stills.isEmpty else { return files }
        var kept: [URL] = []
        for file in files {
            if ClipFile.isClip(file), let identifier = await movieIdentifier(of: file), stills.contains(identifier) {
                continue
            }
            kept.append(file)
        }
        return kept
    }

    /// Apple keeps it under key 17 of its own metadata.
    private static func stillIdentifier(of file: URL) -> String? {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let apple = properties[kCGImagePropertyMakerAppleDictionary] as? [String: Any]
        else { return nil }
        return apple["17"] as? String
    }

    private static func movieIdentifier(of file: URL) async -> String? {
        guard let metadata = try? await AVURLAsset(url: file).load(.metadata) else { return nil }
        let item = AVMetadataItem.metadataItems(
            from: metadata, filteredByIdentifier: .quickTimeMetadataContentIdentifier).first
        return try? await item?.load(.stringValue)
    }
}
