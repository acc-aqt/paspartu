import AppKit
import CollageCore
import SwiftUI

extension View {
    /// Selects, moves and resizes frames with the pointer. Shift adds to the selection. Holding Command turns snapping
    /// off, as in Keynote. A double-click starts cropping, and dragging then moves the media until the user clicks
    /// outside its frame.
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

    private enum PressTarget {
        case handle(FrameHandle)
        case frame(selectionAfterClick: Set<Frame.ID>)
        case croppedMedia
        /// Dragging from here selects by rectangle, in addition to these frames.
        case emptySpace(selected: Set<Frame.ID>)
    }

    private struct Press {
        let target: PressTarget
        let start: CGPoint
        var isDragging = false
        /// The whole distance since the press, in view points.
        var translation = CGSize.zero

        var selectionRect: CGRect? {
            guard case .emptySpace = target, isDragging else { return nil }
            return CGRect(origin: start, size: translation).standardized
        }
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
            .overlay(alignment: .topLeading) {
                if let rect = press?.selectionRect { SelectionRectangle(rect: rect) }
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($isPressed) { _, isPressed, _ in isPressed = true }
                    .onChanged(update)
                    .onEnded { value in
                        update(value)
                        click()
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
        if !press.isDragging, hypot(value.translation.width, value.translation.height) >= Self.dragThreshold {
            press.isDragging = true
            beginDrag(press.target)
        }
        drag(press, snaps: !NSEvent.modifierFlags.contains(.command))
        self.press = press
    }

    private func beginDrag(_ target: PressTarget) {
        switch target {
        case .handle(let handle): editor.beginDrag(.resize(handle))
        case .frame: editor.beginDrag(.move)
        case .croppedMedia: editor.beginCropGesture(.drag)
        case .emptySpace: break
        }
    }

    private func drag(_ press: Press, snaps: Bool) {
        guard press.isDragging else { return }
        let distance = placement.pageDistance(press.translation)
        switch press.target {
        case .handle, .frame:
            editor.drag(by: distance, snapDistance: snaps ? placement.pageLength(Self.snapDistance) : nil)
        case .croppedMedia:
            editor.dragMedia(by: distance)
        case .emptySpace(let selected):
            if let rect = press.selectionRect { editor.select(framesIn: placement.pageRect(rect), addingTo: selected) }
        }
    }

    /// Selects on release, because pressing one of several selected frames may also start to move them all.
    private func click() {
        if let press, !press.isDragging, case .frame(let selection) = press.target { editor.select(selection) }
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
        guard let frame = editor.croppingFrame.flatMap(editor.project.frame(withID:)) else { return false }
        return frame.rect.contains(placement.pagePoint(point))
    }

    private func startPress(at point: CGPoint) -> Press {
        onPress()
        if isInCroppedFrame(point) { return Press(target: .croppedMedia, start: point) }
        if let rect = editor.resizableRect(in: placement), let handle = FrameHandle.handle(at: point, on: rect) {
            return Press(target: .handle(handle), start: point)
        }
        editor.endCropping()
        let isAdding = NSEvent.modifierFlags.contains(.shift)
        guard let frame = editor.frame(at: placement.pagePoint(point)) else {
            if !isAdding { editor.select([]) }
            return Press(target: .emptySpace(selected: editor.selection), start: point)
        }
        if isDoubleClick, !isAdding {
            editor.beginCropping(frame.id)
            if editor.croppingFrame != nil { return Press(target: .croppedMedia, start: point) }
        }
        let selection = editor.selectionAfterClick(on: frame.id, togglesFrame: isAdding)
        if !editor.selection.contains(frame.id) { editor.select(selection) }
        return Press(target: .frame(selectionAfterClick: selection), start: point)
    }
}

private struct SelectionRectangle: View {
    let rect: CGRect

    var body: some View {
        Rectangle()
            .fill(Color.accentColor.opacity(0.15))
            .stroke(Color.accentColor, lineWidth: 1)
            .frame(width: rect.width, height: rect.height)
            .offset(x: rect.minX, y: rect.minY)
            .allowsHitTesting(false)
    }
}
