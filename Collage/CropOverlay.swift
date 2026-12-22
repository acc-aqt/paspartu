import CollageCore
import SwiftUI

/// Crop mode. Shows all media of the cropped frame, with its hidden parts dimmed, and lets the user zoom.
struct CropOverlay: View {
    let editor: Editor
    let placement: PagePlacement
    let size: CGSize

    var body: some View {
        if let frame = editor.project.frames.first(where: { $0.id == editor.croppingFrame }), let media = frame.media {
            ZStack(alignment: .topLeading) {
                WholeMedia(
                    editor: editor, placement: placement, size: size, frame: frame,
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
    let placement: PagePlacement
    let size: CGSize
    let frame: Frame
    let mediaRect: CGRect

    @Environment(\.displayScale) private var displayScale
    @State private var preview: PagePreview

    init(editor: Editor, placement: PagePlacement, size: CGSize, frame: Frame, mediaRect: CGRect) {
        self.editor = editor
        self.placement = placement
        self.size = size
        self.frame = frame
        self.mediaRect = mediaRect
        _preview = State(initialValue: PagePreview(mediaStore: editor.mediaStore))
    }

    var body: some View {
        ZStack {
            if preview.showsAllMedia, let image = preview.image {
                Image(decorative: image, scale: displayScale)
                    .resizable()
                HiddenParts(visible: placement.viewRect(frame.rect).intersection(placement.rect))
                    .fill(.black.opacity(0.6), style: FillStyle(eoFill: true))
            }
        }
        .frame(width: size.width, height: size.height)
        .mask { Path(mediaRect) }
        .allowsHitTesting(false)
        .onChange(of: request, initial: true) { _, new in
            if let project = new.project { preview.show(project, scale: new.scale) }
        }
    }

    private struct Request: Equatable {
        let project: Project?
        let scale: CGFloat
    }

    private var request: Request {
        let area = CGRect(origin: placement.pagePoint(.zero), size: placement.pageDistance(size))
        return Request(
            project: editor.project.showingWholeMedia(of: frame.id, in: area), scale: placement.scale * displayScale)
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
