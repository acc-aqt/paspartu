import AVFoundation
import VideoToolbox

/// Converts HDR pictures to BT.709 with the system's own converter.
///
/// AVFoundation can do this before the compositor gets the pictures, but then the first one of every reader, and
/// sometimes of a player, arrives unconverted with a BT.709 label (ADR 0001).
final class SDRConverter {
    private var session: VTPixelTransferSession?
    private var pool: CVPixelBufferPool?
    private var poolSize = CGSize.zero

    /// Returns SDR pictures as they are.
    func sdr(_ source: CVPixelBuffer) throws -> CVPixelBuffer {
        guard Self.isHDR(source) else { return source }
        let output = try makeBuffer(size: CVImageBufferGetEncodedSize(source))
        guard VTPixelTransferSessionTransferImage(try makeSession(), from: source, to: output) == noErr else {
            throw ExportError.renderingFailed
        }
        if let visibleArea = CVBufferCopyAttachment(source, kCVImageBufferCleanApertureKey, nil) {
            CVBufferSetAttachment(output, kCVImageBufferCleanApertureKey, visibleArea, .shouldPropagate)
        }
        return output
    }

    private static func isHDR(_ buffer: CVPixelBuffer) -> Bool {
        let curve = CVBufferCopyAttachment(buffer, kCVImageBufferTransferFunctionKey, nil) as? String
        return curve == AVVideoTransferFunction_ITU_R_2100_HLG
            || curve == AVVideoTransferFunction_SMPTE_ST_2084_PQ
    }

    private func makeSession() throws -> VTPixelTransferSession {
        if let session { return session }
        var created: VTPixelTransferSession?
        VTPixelTransferSessionCreate(allocator: nil, pixelTransferSessionOut: &created)
        guard let created else { throw ExportError.renderingFailed }
        VTSessionSetProperties(created, propertyDictionary: [
            kVTPixelTransferPropertyKey_DestinationColorPrimaries: kCVImageBufferColorPrimaries_ITU_R_709_2,
            kVTPixelTransferPropertyKey_DestinationTransferFunction: kCVImageBufferTransferFunction_ITU_R_709_2,
            kVTPixelTransferPropertyKey_DestinationYCbCrMatrix: kCVImageBufferYCbCrMatrix_ITU_R_709_2,
        ] as CFDictionary)
        session = created
        return created
    }

    private func makeBuffer(size: CGSize) throws -> CVPixelBuffer {
        if pool == nil || poolSize != size {
            pool = nil
            CVPixelBufferPoolCreate(nil, nil, [
                kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange,
                kCVPixelBufferWidthKey: size.width, kCVPixelBufferHeightKey: size.height,
                kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary,
                kCVPixelBufferMetalCompatibilityKey: true,
            ] as CFDictionary, &pool)
            poolSize = size
        }
        var buffer: CVPixelBuffer?
        if let pool { CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer) }
        guard let buffer else { throw ExportError.renderingFailed }
        return buffer
    }
}
