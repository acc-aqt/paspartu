import CoreImage
import CoreVideo
import ImageIO
import UniformTypeIdentifiers

/// Writes the untouched BGRA bytes for measuring and a PNG for looking at.
func writeStill(_ buffer: CVPixelBuffer, name: String, in folder: URL) throws {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    CVPixelBufferLockBaseAddress(buffer, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
    let width = CVPixelBufferGetWidth(buffer)
    let height = CVPixelBufferGetHeight(buffer)
    guard CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_32BGRA,
          let base = CVPixelBufferGetBaseAddress(buffer)
    else { return print("\(name): unexpected pixel format") }
    var bytes = Data(capacity: width * height * 4)
    for row in 0..<height {
        bytes.append(Data(bytes: base + row * CVPixelBufferGetBytesPerRow(buffer), count: width * 4))
    }
    try bytes.write(to: folder.appending(path: "\(name).bgra"))
    print("\(name): \(width)x\(height)")
    let image = CIImage(cvPixelBuffer: buffer)
    try writePNG(CIContext().createCGImage(image, from: image.extent)!, name: name, in: folder)
}

func writePNG(_ image: CGImage, name: String, in folder: URL) throws {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let url = folder.appending(path: "\(name).png")
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { return }
    CGImageDestinationAddImage(destination, image, nil)
    CGImageDestinationFinalize(destination)
}

/// Same values as in the exported file, so both can be compared number by number.
func convertedToVideoColors(_ image: CGImage) -> CGImage {
    let ciImage = CIImage(cgImage: image)
    let space = CGColorSpace(name: CGColorSpace.coreMedia709)!
    return CIContext().createCGImage(ciImage, from: ciImage.extent, format: .RGBA8, colorSpace: space)!
}
