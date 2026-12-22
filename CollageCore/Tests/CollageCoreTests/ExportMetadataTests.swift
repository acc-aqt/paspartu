import AVFoundation
import CollageCore
import ImageIO
import Testing

/// Exports carry no watermark and nothing about the originals, the user or the app.
@MainActor @Suite(.serialized) struct ExportMetadataTests {
    let folder: TestFolder
    let editor = Editor()

    init() throws {
        folder = try TestFolder()
    }

    /// Every text the originals below contain that must not reach an export.
    private static let secrets = ["47.37", "8.54", "SecretCamera", "SecretTitle", "SecretBeach"]

    private func addPhoto() async throws {
        let plain = try folder.photo("plain.jpg", color: .grey)
        let photo = folder.url.appending(path: "SecretBeach.jpg")
        let source = try #require(CGImageSourceCreateWithURL(plain as CFURL, nil))
        let destination = try #require(CGImageDestinationCreateWithURL(photo as CFURL, "public.jpeg" as CFString, 1, nil))
        CGImageDestinationAddImageFromSource(destination, source, 0, [
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 47.37, kCGImagePropertyGPSLatitudeRef: "N",
                kCGImagePropertyGPSLongitude: 8.54, kCGImagePropertyGPSLongitudeRef: "E",
            ],
            kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFModel: "SecretCamera"],
        ] as CFDictionary)
        try #require(CGImageDestinationFinalize(destination))
        #expect(await editor.importMedia(from: [photo], onto: .page).isEmpty)
        let copy = try #require(editor.project.frames.compactMap(\.media).last)
        #expect(try imageProperties(editor.mediaStore.url(for: copy))[kCGImagePropertyGPSDictionary] != nil)
    }

    private func addClip() async throws {
        let plain = try await folder.clip("plain.mov", TestClip(secondsPerPicture: 0.3, sound: TestSound(seconds: 0.3)))
        let clip = folder.url.appending(path: "SecretBeach.mov")
        let session = try #require(AVAssetExportSession(
            asset: AVURLAsset(url: plain), presetName: AVAssetExportPresetPassthrough))
        session.metadata = [
            item(.quickTimeMetadataLocationISO6709, "+47.3700+008.5400/"), item(.quickTimeMetadataModel, "SecretCamera"),
            item(.commonIdentifierTitle, "SecretTitle"),
        ]
        try await session.export(to: clip, as: .mov)
        #expect(await editor.importMedia(from: [clip], onto: .page).isEmpty)
        #expect(try await !AVURLAsset(url: clip).load(.metadata).isEmpty)
    }

    private func item(_ identifier: AVMetadataIdentifier, _ value: String) -> AVMetadataItem {
        let item = AVMutableMetadataItem()
        item.identifier = identifier
        item.dataType = kCMMetadataBaseDataType_UTF8 as String
        item.value = value as NSString
        return item
    }

    private func imageProperties(_ file: URL) throws -> [CFString: Any] {
        let source = try #require(CGImageSourceCreateWithURL(file as CFURL, nil))
        return try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
    }

    private func expectNoSecrets(in file: URL, _ sourceLocation: SourceLocation = #_sourceLocation) throws {
        let data = try Data(contentsOf: file)
        let app = ["paspartu", "collage", "CoreImage", "Core Image", NSUserName(), NSFullUserName()]
        for text in Self.secrets + app where !text.isEmpty {
            for spelling in [text, text.lowercased(), text.capitalized] {
                #expect(data.range(of: Data(spelling.utf8)) == nil, "\(spelling)", sourceLocation: sourceLocation)
            }
        }
        let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
        let extended = attributes[FileAttributeKey(rawValue: "NSFileExtendedAttributes")] as? [String: Any] ?? [:]
        // The system itself marks every file with the first one.
        #expect(Set(extended.keys).subtracting(["com.apple.provenance"]).isEmpty, sourceLocation: sourceLocation)
    }

    @Test(arguments: [ImageFormat.jpg, .png], [false, true])
    func imagesDescribeOnlyTheirPixels(format: ImageFormat, hasClip: Bool) async throws {
        try await addPhoto()
        if hasClip { try await addClip() }
        let output = folder.url.appending(path: "out")

        try await editor.exportImage(format: format, scale: .x1, to: output)

        let properties = try imageProperties(output)
        #expect(properties[kCGImagePropertyGPSDictionary] == nil)
        #expect(properties[kCGImagePropertyMakerAppleDictionary] == nil)
        try expectNoSecrets(in: output)
    }

    @Test func videosDescribeOnlyTheirPictureAndSound() async throws {
        try await addPhoto()
        try await addClip()
        let output = folder.url.appending(path: "out.mp4")

        try await editor.exportVideo(to: output)

        let asset = AVURLAsset(url: output)
        #expect(try await asset.load(.metadata).isEmpty)
        let tracks = try await asset.load(.tracks)
        #expect(tracks.map(\.mediaType) == [.video, .audio])
        for track in tracks { #expect(try await track.load(.metadata).isEmpty) }
        try expectNoSecrets(in: output)
    }
}
