import CollageCore
import SwiftUI

/// Crop mode. Shows all media of the cropped frame, with its hidden parts dimmed, and lets the user zoom.
struct CropOverlay: View {
    let editor: Editor
    let playback: PagePlayer
    let placement: PagePlacement
    let size: CGSize

    var body: some View {
        if let frame = editor.project.frames.first(where: { $0.id == editor.croppingFrame }), let media = frame.media {
            ZStack(alignment: .topLeading) {
                WholeMedia(
                    editor: editor, playback: playback, placement: placement, size: size, frame: frame, media: media,
                    mediaRect: placement.viewRect(frame.crop.mediaRect(for: media.pixelSize, in: frame.rect)))
                DragArea(rect: placement.viewRect(frame.rect))
                CropZoomInput(editor: editor, placement: placement)
            }
            .id(frame.id)
        }
    }
}

private struct WholeMedia: View {
    let editor: Editor
    let playback: PagePlayer
    let placement: PagePlacement
    let size: CGSize
    let frame: Frame
    let media: Media
    let mediaRect: CGRect

    @Environment(\.displayScale) private var displayScale
    @State private var preview: PagePreview
    /// Follows the playhead except during playback.
    @State private var clipTime: TimeInterval

    init(
        editor: Editor, playback: PagePlayer, placement: PagePlacement, size: CGSize, frame: Frame, media: Media,
        mediaRect: CGRect
    ) {
        self.editor = editor
        self.playback = playback
        self.placement = placement
        self.size = size
        self.frame = frame
        self.media = media
        self.mediaRect = mediaRect
        _preview = State(initialValue: PagePreview(mediaStore: editor.mediaStore))
        _clipTime = State(initialValue: playback.time)
    }

    var body: some View {
        ZStack {
            if preview.showsAllMedia, let image = preview.image {
                Image(decorative: image, scale: displayScale)
                    .resizable()
                hiddenParts
                    .foregroundStyle(.black.opacity(0.6))
            }
        }
        .frame(width: size.width, height: size.height)
        .mask { Path(mediaRect) }
        .mask { if playback.isPlaying { hiddenParts } else { Rectangle() } }
        .allowsHitTesting(false)
        .onChange(of: request, initial: true) { _, new in
            if let project = new.project { preview.show(project, scale: new.scale, clipTime: new.clipTime) }
        }
        .onChange(of: playback.isPlaying ? nil : playback.time) { _, time in
            if let time { clipTime = time }
        }
    }

    private var hiddenParts: some View {
        HiddenParts(visible: placement.viewRect(frame.rect).intersection(placement.rect))
            .fill(style: FillStyle(eoFill: true))
    }

    private struct Request: Equatable {
        let project: Project?
        let scale: CGFloat
        let clipTime: TimeInterval?
    }

    private var request: Request {
        let area = CGRect(origin: placement.pagePoint(.zero), size: placement.pageDistance(size))
        return Request(
            project: editor.project.showingWholeMedia(of: frame.id, in: area), scale: placement.scale * displayScale,
            clipTime: media.clip == nil ? nil : clipTime)
    }
}

/// Everything except the visible part of the frame. Fill it with the even-odd rule.
nonisolated private struct HiddenParts: Shape {
    let visible: CGRect

    func path(in rect: CGRect) -> Path {
        var path = Path(rect)
        path.addRect(visible)
        return path
    }
}

private struct DragArea: View {
    let rect: CGRect

    var body: some View {
        Color.clear
            .contentShape(Rectangle())
            .pointerStyle(.grabIdle)
            .frame(width: rect.width, height: rect.height)
            .offset(x: rect.minX, y: rect.minY)
    }
}
