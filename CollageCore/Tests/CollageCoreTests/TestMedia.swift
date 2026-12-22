import CollageCore
import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

struct RGB: Equatable {
    var red: Int
    var green: Int
    var blue: Int

    func isClose(to other: RGB, tolerance: Int = 12) -> Bool {
        abs(red - other.red) <= tolerance && abs(green - other.green) <= tolerance && abs(blue - other.blue) <= tolerance
    }

    static let red = RGB(red: 200, green: 30, blue: 30)
    static let green = RGB(red: 30, green: 160, blue: 30)
    static let blue = RGB(red: 30, green: 30, blue: 200)
    static let grey = RGB(red: 128, green: 128, blue: 128)
    static let white = RGB(red: 255, green: 255, blue: 255)

    var cgColor: CGColor {
        CGColor(srgbRed: CGFloat(red) / 255, green: CGFloat(green) / 255, blue: CGFloat(blue) / 255, alpha: 1)
    }
}

/// A folder that lasts as long as the test that owns it.
final class TestFolder: Sendable {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory.appending(path: "collage-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }

    var contents: [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []
    }

    /// `draw` paints on a canvas with the origin at the top left, already filled with `color`.
    func photo(
        _ name: String, width: Int = 300, height: Int = 200, color: RGB = .red,
        orientation: CGImagePropertyOrientation = .up, contentIdentifier: String? = nil,
        draw: (CGContext) -> Void = { _ in }
    ) throws -> URL {
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        context.setFillColor(color.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        draw(context)

        let file = url.appending(path: name)
        let type = try #require(UTType(filenameExtension: file.pathExtension))
        var properties: [CFString: Any] = [
            kCGImagePropertyOrientation: orientation.rawValue,
            kCGImageDestinationLossyCompressionQuality: 1,
        ]
        if let contentIdentifier { properties[kCGImagePropertyMakerAppleDictionary] = ["17": contentIdentifier] }
        let image = try #require(context.makeImage())
        // The system's HEIC encoder can be busy while other tests write clips.
        let isWritten = (0..<10).contains { attempt in
            if attempt > 0 { Thread.sleep(forTimeInterval: 0.1) }
            guard let destination = CGImageDestinationCreateWithURL(
                file as CFURL, type.identifier as CFString, 1, nil) else { return false }
            CGImageDestinationAddImage(destination, image, properties as CFDictionary)
            return CGImageDestinationFinalize(destination)
        }
        try #require(isWritten)
        return file
    }

    /// The page as an image export shows it.
    @MainActor func exportedPage(of editor: Editor) async throws -> Pixels {
        let output = url.appending(path: "page-\(UUID().uuidString).png")
        try await editor.exportImage(format: .png, scale: .x1, to: output)
        return try Pixels(file: output)
    }

    func file(_ name: String, containing data: Data) throws -> URL {
        let file = url.appending(path: name)
        try data.write(to: file)
        return file
    }
}

/// A disk with no more than `freeBytes` left, that lasts as long as the test that owns it.
final class FullDisk: Sendable {
    let url: URL
    private let folder: TestFolder

    init(freeBytes: Int) throws {
        folder = try TestFolder()
        url = folder.url.appending(path: "disk", directoryHint: .isDirectory)
        let image = folder.url.appending(path: "disk.dmg")
        try Self.hdiutil("create", "-size", "8m", "-fs", "HFS+", "-volname", "CollageTest", image.path)
        try Self.hdiutil("attach", "-nobrowse", "-mountpoint", url.path, image.path)
        let attributes = try FileManager.default.attributesOfFileSystem(forPath: url.path)
        let free = try #require(attributes[.systemFreeSize] as? Int)
        try Data(count: free - freeBytes).write(to: url.appending(path: "filler"))
    }

    deinit {
        try? Self.hdiutil("detach", "-force", url.path)
    }

    private static func hdiutil(_ arguments: String...) throws {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/hdiutil")
        process.arguments = arguments + ["-quiet"]
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        try #require(process.terminationStatus == 0)
    }
}

/// Reads sRGB pixels, addressed from the top left.
struct Pixels {
    let width: Int
    let height: Int
    private let data: [UInt8]

    init(_ image: CGImage) throws {
        width = image.width
        height = image.height
        var data = [UInt8](repeating: 0, count: width * height * 4)
        let context = try #require(CGContext(
            data: &data, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        self.data = data
    }

    /// Converts from the color space that the buffer declares.
    init(_ buffer: CVPixelBuffer) throws {
        let image = CIImage(cvPixelBuffer: buffer)
        try self.init(try #require(CIContext().createCGImage(
            image, from: image.extent, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)))
    }

    init(file: URL) throws {
        let source = try #require(CGImageSourceCreateWithURL(file as CFURL, nil))
        try self.init(try #require(CGImageSourceCreateImageAtIndex(source, 0, nil)))
    }

    subscript(x: Int, y: Int) -> RGB {
        let offset = (y * width + x) * 4
        return RGB(red: Int(data[offset]), green: Int(data[offset + 1]), blue: Int(data[offset + 2]))
    }
}

extension CGContext {
    func fill(_ rect: CGRect, with color: RGB) {
        setFillColor(color.cgColor)
        fill(rect)
    }
}

extension Project {
    /// The width of each frame's media in tens of pixels, from the back to the front. 0 stands for an empty frame.
    var photoNumbers: [Int] {
        frames.map { Int($0.media?.pixelSize.width ?? 0) / 10 }
    }

    /// The same project as if it had been saved with another margin and gap.
    func with(margin: Double, gap: Double) throws -> Project {
        var json = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(self)) as? [String: Any])
        json["margin"] = margin
        json["gap"] = gap
        return try JSONDecoder().decode(Project.self, from: JSONSerialization.data(withJSONObject: json))
    }
}
