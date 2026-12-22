import CollageCore
import SwiftUI

/// Shows the page as the core renders it, with hints on the empty frames.
struct PageView: View {
    let editor: Editor
    let preview: PagePreview
    let placement: PagePlacement

    @Environment(\.displayScale) private var displayScale

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let image = preview.image {
                Image(decorative: image, scale: displayScale)
                    .resizable()
                    .frame(width: placement.rect.width, height: placement.rect.height)
                    .offset(x: placement.rect.minX, y: placement.rect.minY)
            }
            if let player = preview.playback.player {
                PlayerView(player: player)
                    .frame(width: placement.rect.width, height: placement.rect.height)
                    .offset(x: placement.rect.minX, y: placement.rect.minY)
                    .accessibilityHidden(true)
            }
            ZStack(alignment: .topLeading) {
                ForEach(editor.project.frames) { frame in
                    if isEmptyAndUncovered(frame) {
                        EmptyFrameHint(rect: placement.viewRect(frame.rect))
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .clipShape(PageShape(rect: placement.rect))
        }
        .onChange(of: request, initial: true) { _, new in
            preview.show(new.project, scale: new.scale, trimming: new.trimming)
        }
    }

    private struct Request: Equatable {
        let project: Project
        let scale: CGFloat
        let trimming: ActiveTrim?
    }

    private var request: Request {
        Request(
            project: editor.project, scale: placement.scale * displayScale, trimming: editor.activeTrim)
    }

    private func isEmptyAndUncovered(_ frame: Frame) -> Bool {
        let center = CGPoint(x: frame.rect.midX, y: frame.rect.midY)
        return frame.media == nil && editor.project.frame(at: center)?.id == frame.id
    }
}

nonisolated private struct PageShape: Shape {
    let rect: CGRect

    func path(in _: CGRect) -> Path { Path(rect) }
}

private struct EmptyFrameHint: View {
    let rect: CGRect

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "photo")
                .font(.title2)
            Text("Drop a photo or clip here")
                .font(.callout)
        }
        .foregroundStyle(Color(white: 0.4))
        .frame(width: rect.width, height: rect.height)
        .clipped()
        .offset(x: rect.minX, y: rect.minY)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
    }
}
