import CollageCore
import CoreGraphics
import Foundation
import Testing

@MainActor @Suite struct MediaThumbnailTests {
    let folder: TestFolder
    let editor = Editor()

    init() throws {
        folder = try TestFolder()
    }

    private func importPhoto(_ photo: URL) async throws -> Media {
        _ = await editor.importMedia(from: [photo], onto: .frame(editor.project.frames[0].id))
        return try #require(editor.project.frames[0].media)
    }

    @Test func mediaKeepsTheNameOfTheOriginalFile() async throws {
        let media = try await importPhoto(try folder.photo("Beach at noon.jpg"))

        #expect(media.name == "Beach at noon")
    }

    @Test func aThumbnailIsSmallAndUpright() async throws {
        let photo = try folder.photo("a.jpg", width: 1200, height: 800, orientation: .right)
        let media = try await importPhoto(photo)

        let image = try #require(await MediaThumbnails(mediaStore: editor.mediaStore).thumbnail(of: media))

        #expect(image.height == 160)
        #expect((106...107).contains(image.width))
        #expect(try Pixels(image)[50, 80].isClose(to: .red))
    }

    @Test func aThumbnailIsDecodedOnlyOnce() async throws {
        let media = try await importPhoto(try folder.photo("a.png"))
        let thumbnails = MediaThumbnails(mediaStore: editor.mediaStore)
        let first = try #require(await thumbnails.thumbnail(of: media))

        try FileManager.default.removeItem(at: editor.mediaStore.url(for: media))

        #expect(await thumbnails.thumbnail(of: media) === first)
    }

    @Test func aMissingFileHasNoThumbnail() async throws {
        let media = try await importPhoto(try folder.photo("a.png"))
        try FileManager.default.removeItem(at: editor.mediaStore.url(for: media))

        #expect(await MediaThumbnails(mediaStore: editor.mediaStore).thumbnail(of: media) == nil)
    }
}
