import AppKit
import CollageCore
import SwiftUI

extension View {
    /// Selects, moves and resizes frames with the pointer. Holding Command turns snapping off, as in Keynote.
    func arrangesFrames(
        of editor: Editor, placement: PagePlacement, onPress: @escaping () -> Void
    ) -> some View {
        modifier(ArrangeGesture(editor: editor, placement: placement, onPress: onPress))
    }
}

private struct ArrangeGesture: ViewModifier {
    let editor: Editor
    let placement: PagePlacement
    let onPress: () -> Void

    private struct Press {
        /// Nil after pressing empty space.
        var drag: FrameDrag?
        var isDragging = false
        /// The whole distance since the press, in view points.
        var translation = CGSize.zero
    }

    @State private var press: Press?
    /// Also becomes false when the system cancels the gesture, unlike `onEnded`.
    @GestureState private var isPressed = false

    /// In view points, so that a click with a shaky hand moves nothing.
    private static let dragThreshold: CGFloat = 3
    /// In view points, so that snapping feels the same at any window size.
    private static let snapDistance: CGFloat = 5

    func body(content: Content) -> some View {
        content
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($isPressed) { _, isPressed, _ in isPressed = true }
                    .onChanged(update)
                    .onEnded { value in
                        update(value)
                        finish()
                    })
            .onModifierKeysChanged(mask: .command) { _, modifiers in
                if let press { drag(press, snaps: !modifiers.contains(.command)) }
            }
            .onChange(of: isPressed) { _, isPressed in
                if !isPressed { finish() }
            }
    }

    private func update(_ value: DragGesture.Value) {
        var press = press ?? startPress(at: value.startLocation)
        press.translation = value.translation
        if let drag = press.drag, !press.isDragging,
           hypot(value.translation.width, value.translation.height) >= Self.dragThreshold {
            press.isDragging = true
            editor.beginDrag(drag)
        }
        drag(press, snaps: !NSEvent.modifierFlags.contains(.command))
        self.press = press
    }

    private func drag(_ press: Press, snaps: Bool) {
        guard press.isDragging else { return }
        editor.drag(
            by: placement.pageDistance(press.translation),
            snapDistance: snaps ? placement.pageLength(Self.snapDistance) : nil)
    }

    private func finish() {
        press = nil
        editor.endDrag()
    }

    private func startPress(at point: CGPoint) -> Press {
        onPress()
        if let rect = editor.resizableRect(in: placement), let handle = FrameHandle.handle(at: point, on: rect) {
            return Press(drag: .resize(handle))
        }
        guard let frame = editor.frame(at: placement.pagePoint(point)) else {
            editor.select([])
            return Press()
        }
        if !editor.selection.contains(frame.id) { editor.select([frame.id]) }
        return Press(drag: .move)
    }
}
