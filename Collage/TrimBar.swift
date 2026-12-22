import CollageCore
import SwiftUI

/// The whole clip as a bar, with a handle at each end of the part that plays. The page shows the frame at the handle
/// that is being dragged. Keyboard and VoiceOver use the fields for exact times instead.
struct TrimBar: View {
    let editor: Editor
    let frame: Frame.ID
    let clip: Clip

    fileprivate static let handleWidth: CGFloat = 12
    fileprivate static let height: CGFloat = 32

    var body: some View {
        GeometryReader { geometry in
            let pointsPerSecond = max(geometry.size.width - 2 * Self.handleWidth, 1) / clip.duration
            let start = clip.trimStart * pointsPerSecond
            let end = clip.trimEnd * pointsPerSecond + Self.handleWidth
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 6)
                    .fill(.quaternary)
                Rectangle()
                    .fill(.yellow.opacity(0.25))
                    .border(.yellow, width: 2)
                    .frame(width: end - start)
                    .offset(x: start + Self.handleWidth / 2)
                TrimHandle(editor: editor, edge: .start, frame: frame, clip: clip, pointsPerSecond: pointsPerSecond)
                    .offset(x: start)
                TrimHandle(editor: editor, edge: .end, frame: frame, clip: clip, pointsPerSecond: pointsPerSecond)
                    .offset(x: end)
            }
        }
        .frame(height: Self.height)
        .accessibilityHidden(true)
    }
}

private struct TrimHandle: View {
    let editor: Editor
    let edge: TrimEdge
    let frame: Frame.ID
    let clip: Clip
    let pointsPerSecond: CGFloat

    /// Where the point was when the drag began.
    @State private var startTime: TimeInterval?
    /// Also becomes false when the system cancels the drag.
    @GestureState private var isPressed = false

    var body: some View {
        UnevenRoundedRectangle(
            topLeadingRadius: edge == .start ? 6 : 0, bottomLeadingRadius: edge == .start ? 6 : 0,
            bottomTrailingRadius: edge == .end ? 6 : 0, topTrailingRadius: edge == .end ? 6 : 0)
            .fill(.yellow)
            .overlay { Capsule().fill(.black.opacity(0.6)).frame(width: 2, height: 12) }
            .frame(width: TrimBar.handleWidth, height: TrimBar.height)
            .contentShape(Rectangle())
            .pointerStyle(.frameResize(position: edge == .start ? .leading : .trailing))
            .help(edge == .start ? "Drag to choose where the clip starts" : "Drag to choose where the clip ends")
            .gesture(drag)
            .onChange(of: isPressed) { _, isPressed in
                if isPressed { return }
                startTime = nil
                editor.endTrimming()
            }
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .updating($isPressed) { _, isPressed, _ in isPressed = true }
            .onChanged { value in
                if startTime == nil { editor.beginTrimming(edge, of: frame) }
                let start = startTime ?? (edge == .start ? clip.trimStart : clip.trimEnd)
                startTime = start
                editor.trim(to: start + value.translation.width / pointsPerSecond)
            }
    }
}
