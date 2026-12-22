import AppKit
import CollageCore
import SwiftUI

extension View {
    /// Selects, moves and resizes frames with the pointer. Holding Command turns snapping off, as in Keynote. A
    /// double-click starts cropping, and dragging then moves the media until the user clicks outside its frame.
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

    private enum DragTarget {
        case frames(FrameDrag)
        case croppedMedia
    }

    private struct Press {
        /// Nil after pressing empty space.
        var target: DragTarget?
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
        if let target = press.target, !press.isDragging,
           hypot(value.translation.width, value.translation.height) >= Self.dragThreshold {
            press.isDragging = true
            begin(target)
        }
        drag(press, snaps: !NSEvent.modifierFlags.contains(.command))
        self.press = press
    }

    private func begin(_ target: DragTarget) {
        switch target {
        case .frames(let drag): editor.beginDrag(drag)
        case .croppedMedia: editor.beginCropGesture(.drag)
        }
    }

    private func drag(_ press: Press, snaps: Bool) {
        guard press.isDragging, let target = press.target else { return }
        let distance = placement.pageDistance(press.translation)
        switch target {
        case .frames: editor.drag(by: distance, snapDistance: snaps ? placement.pageLength(Self.snapDistance) : nil)
        case .croppedMedia: editor.dragMedia(by: distance)
        }
    }

    private func finish() {
        press = nil
        editor.endDrag()
        editor.endCropGesture(.drag)
    }

    /// A SwiftUI double tap would also count quick clicks on two different frames.
    private var isDoubleClick: Bool {
        guard let event = NSApp.currentEvent, event.type == .leftMouseDown else { return false }
        return event.clickCount == 2
    }

    private func isInCroppedFrame(_ point: CGPoint) -> Bool {
        editor.project.frames.contains {
            $0.id == editor.croppingFrame && $0.rect.contains(placement.pagePoint(point))
        }
    }

    private func startPress(at point: CGPoint) -> Press {
        onPress()
        if isInCroppedFrame(point) { return Press(target: .croppedMedia) }
        if let rect = editor.resizableRect(in: placement), let handle = FrameHandle.handle(at: point, on: rect) {
            return Press(target: .frames(.resize(handle)))
        }
        editor.endCropping()
        guard let frame = editor.frame(at: placement.pagePoint(point)) else {
            editor.select([])
            return Press()
        }
        if isDoubleClick {
            editor.beginCropping(frame.id)
            if editor.croppingFrame != nil { return Press(target: .croppedMedia) }
        }
        if !editor.selection.contains(frame.id) { editor.select([frame.id]) }
        return Press(target: .frames(.move))
    }
}
