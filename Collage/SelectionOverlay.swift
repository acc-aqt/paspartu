import CollageCore
import SwiftUI

/// Outlines the selected frames, also where they reach outside the page. A single one gets handles.
struct SelectionOverlay: View {
    let editor: Editor
    let placement: PagePlacement

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(editor.project.frames.filter { editor.selection.contains($0.id) }) { frame in
                let rect = placement.viewRect(frame.rect)
                Rectangle()
                    .stroke(Color.accentColor, lineWidth: 2)
                    .frame(width: rect.width, height: rect.height)
                    .offset(x: rect.minX, y: rect.minY)
                    .allowsHitTesting(false)
            }
            if let rect = editor.resizableRect(in: placement) {
                ForEach(FrameHandle.allCases, id: \.self) { handle in
                    HandleView(handle: handle)
                        .position(handle.point(on: rect))
                }
            }
        }
    }
}

extension Editor {
    /// Where the frame that shows handles lies in the workspace. Several selected frames can't be resized together,
    /// and cropping leaves the frame as it is.
    func resizableRect(in placement: PagePlacement) -> CGRect? {
        guard croppingFrame == nil, selection.count == 1, let frame = project.frames.first(where: { selection.contains($0.id) }) else {
            return nil
        }
        return placement.viewRect(frame.rect)
    }
}

extension FrameHandle {
    private static let grabDistance: CGFloat = 9

    func point(on rect: CGRect) -> CGPoint {
        CGPoint(x: rect.minX + position.x * rect.width, y: rect.minY + position.y * rect.height)
    }

    /// The closest handle within reach of the pointer.
    static func handle(at point: CGPoint, on rect: CGRect) -> FrameHandle? {
        func distance(_ handle: FrameHandle) -> CGFloat {
            let center = handle.point(on: rect)
            return hypot(center.x - point.x, center.y - point.y)
        }
        return allCases.filter { distance($0) <= grabDistance }.min { distance($0) < distance($1) }
    }

    fileprivate var resizePosition: FrameResizePosition {
        switch self {
        case .topLeft: .topLeading
        case .top: .top
        case .topRight: .topTrailing
        case .right: .trailing
        case .bottomRight: .bottomTrailing
        case .bottom: .bottom
        case .bottomLeft: .bottomLeading
        case .left: .leading
        }
    }
}

private struct HandleView: View {
    let handle: FrameHandle

    var body: some View {
        Rectangle()
            .fill(.white)
            .stroke(Color.accentColor, lineWidth: 1.5)
            .frame(width: 9, height: 9)
            .padding(4)
            .contentShape(Rectangle())
            .pointerStyle(.frameResize(position: handle.resizePosition))
    }
}
