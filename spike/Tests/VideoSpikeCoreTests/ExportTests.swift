import AVFoundation
import Testing
import VideoSpikeCore

@Suite(.serialized) final class ExportTests {
    let folder: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "video-spike-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    @Test func exportIsAStoryVideoThatLastsAsLongAsTheLongestClip() async throws {
        let long = folder.appending(path: "long.mov")
        let short = folder.appending(path: "short.mov")
        try await writePortraitClip(to: long, seconds: [(.red, .blue), (.red, .blue), (.red, .blue)], withAudio: true)
        try await writePortraitClip(to: short, seconds: [(.green, .blue)])
        let output = folder.appending(path: "out.mp4")

        let rendition = try await Collage.stack(clips: [long, short]).makeRendition()
        try await rendition.export(to: output)

        let asset = AVURLAsset(url: output)
        #expect(abs(try await asset.load(.duration).seconds - 3) < 0.05)
        let video = try #require(try await asset.loadTracks(withMediaType: .video).first)
        #expect(try await video.load(.naturalSize) == CGSize(width: 1080, height: 1920))
        #expect(abs(try await video.load(.nominalFrameRate) - 30) < 0.01)
        let format = try #require(try await video.load(.formatDescriptions).first)
        #expect(format.mediaSubType == .h264)
        #expect(format.extensions[.colorPrimaries] == .colorPrimaries(.itu_R_709_2))
        #expect(format.extensions[.transferFunction] == .transferFunction(.itu_R_709_2))
        #expect(format.extensions[.yCbCrMatrix] == .yCbCrMatrix(.itu_R_709_2))
        let audio = try #require(try await asset.loadTracks(withMediaType: .audio).first)
        #expect(try await audio.load(.formatDescriptions).first?.mediaSubType == .mpeg4AAC)
    }

    /// The page holds clip A (red over blue), clip B (green then yellow, each over blue) and a photo over both.
    @Test(arguments: [HDRConversion.avFoundation, .coreImage])
    func exportShowsUprightLoopingClipsWithThePhotoOnTop(conversion: HDRConversion) async throws {
        let a = folder.appending(path: "a.mov")
        let b = folder.appending(path: "b.mov")
        let hlg = folder.appending(path: "hlg.mov")
        let photo = folder.appending(path: "photo.png")
        try await writePortraitClip(to: a, seconds: Array(repeating: (.red, .blue), count: 5))
        try await writePortraitClip(to: b, seconds: [(.green, .blue), (.yellow, .blue)])
        try await writePortraitClip(to: hlg, seconds: [(.red, .blue)], hlg: true)
        try writePhoto(to: photo, color: RGB(red: 128, green: 128, blue: 128))
        let output = folder.appending(path: "out.mp4")

        try await Collage.stack(clips: [a, b, hlg], photo: photo).makeRendition(hdrConversion: conversion).export(to: output)

        #expect(try await pixel(in: output, at: 0.5, x: 300, y: 100).isClose(to: .red))
        #expect(try await pixel(in: output, at: 0.5, x: 300, y: 620).isClose(to: .blue))
        for (time, expected) in [(0.5, RGB.green), (1.5, .yellow), (2.5, .green), (3.5, .yellow), (4.5, .green)] {
            let color = try await pixel(in: output, at: time, x: 300, y: 700)
            #expect(color.isClose(to: expected), "\(color) at \(time) s")
        }
        let sRGBMidGreyIn709 = RGB(red: 116, green: 116, blue: 116)
        for y in [480, 760, 840] {
            let color = try await pixel(in: output, at: 2.5, x: 760, y: y)
            #expect(color.isClose(to: sRGBMidGreyIn709, tolerance: 3), "\(color) at y \(y)")
        }
        for (x, y) in [(30, 960), (540, 660), (540, 1900)] {
            #expect(try await pixel(in: output, at: 2.5, x: x, y: y).isClose(to: .white, tolerance: 1))
        }
    }
}
