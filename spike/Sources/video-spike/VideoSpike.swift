import AppKit
import AVFoundation
import VideoSpikeCore

private let usage = """
    video-spike preview   --clip <path>... [--photo <path>] [--hdr avfoundation|coreimage] [--stills <s,s,...> --out <folder>] [--keep]
    video-spike export    --clip <path>... [--photo <path>] [--hdr avfoundation|coreimage] --out <file.mp4>
    video-spike reference --clip <path> --stills <s,s,...> --out <folder>
    """

@main
struct VideoSpike {
    /// Not async: NSApplication.run() inside an async main would block every other main actor task.
    @MainActor static func main() {
        let arguments = Arguments(Array(CommandLine.arguments.dropFirst()))
        Task { @MainActor in
            do {
                switch arguments.command {
                case "preview": try await preview(arguments)
                case "export": try await export(arguments)
                case "reference": try await reference(arguments)
                default: print(usage)
                }
                if !arguments.keepOpen { exit(0) }
            } catch {
                print("error: \(error)")
                exit(1)
            }
        }
        NSApplication.shared.run()
    }

    private static func export(_ arguments: Arguments) async throws {
        guard let output = arguments.output else { return print(usage) }
        let rendition = try await arguments.makeRendition()
        let start = Date()
        try await rendition.export(to: output)
        let seconds = Date().timeIntervalSince(start)
        let log = RenderLog.shared.takeAll()
        print("exported \(rendition.frameCount) frames (\(rendition.duration.seconds) s) in \(format(seconds)) s")
        print("rendered \(log.count), missing source frames \(log.map(\.missingSourceFrames).reduce(0, +))")
    }

    @MainActor private static func preview(_ arguments: Arguments) async throws {
        let rendition = try await arguments.makeRendition()
        NSApplication.shared.setActivationPolicy(.regular)
        let window = PreviewWindow(rendition: rendition)
        window.show()
        try await window.playAndMeasure()
        guard let folder = arguments.output else { return }
        for seconds in arguments.stills {
            let buffer = try await window.previewFrame(at: seconds)
            try writeStill(buffer, name: "preview-\(seconds)", in: folder)
        }
    }

    /// The clip alone, converted to SDR by AVAssetImageGenerator, to judge the renderer's colors against.
    private static func reference(_ arguments: Arguments) async throws {
        guard let clip = arguments.clips.first, let folder = arguments.output else { return print(usage) }
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: clip))
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        generator.dynamicRangePolicy = .forceSDR
        for seconds in arguments.stills {
            let image = try await generator.image(at: CMTime(seconds: seconds, preferredTimescale: 600)).image
            try writePNG(convertedToVideoColors(image), name: "reference-\(seconds)", in: folder)
        }
    }
}

struct Arguments {
    var command = ""
    var clips: [URL] = []
    var photo: URL?
    var hdrConversion = HDRConversion.avFoundation
    var stills: [Double] = []
    var output: URL?
    var keepOpen = false

    init(_ values: [String]) {
        var rest = values[...]
        command = rest.popFirst() ?? ""
        while let option = rest.popFirst() {
            switch option {
            case "--clip": clips.append(URL(filePath: rest.popFirst() ?? ""))
            case "--photo": photo = rest.popFirst().map { URL(filePath: $0) }
            case "--hdr": hdrConversion = HDRConversion(rawValue: rest.popFirst() ?? "") ?? .avFoundation
            case "--stills": stills = (rest.popFirst() ?? "").split(separator: ",").compactMap { Double($0) }
            case "--out": output = rest.popFirst().map { URL(filePath: $0) }
            case "--keep": keepOpen = true
            default: print("ignoring \(option)")
            }
        }
    }

    func makeRendition() async throws -> Rendition {
        try await Collage.stack(clips: clips, photo: photo).makeRendition(hdrConversion: hdrConversion)
    }
}

func format(_ value: Double) -> String {
    String(format: "%.2f", value)
}
