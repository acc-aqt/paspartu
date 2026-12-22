import AppKit
import CollageCore
import SwiftUI

/// Edit menu. Delete and Select All are the standard menu items.
///
/// The items send commands to whatever has the focus, so a dialog or text field keeps its own undo. They hold no
/// state, because SwiftUI may refresh menu items only when their menu opens: a shortcut would find Undo still disabled
/// after an edit.
struct EditCommands: Commands {
    var body: some Commands {
        CommandGroup(replacing: .undoRedo) {
            Button("Undo") { send(#selector(EditResponder.undo)) }
                .keyboardShortcut("z")
            Button("Redo") { send(#selector(EditResponder.redo)) }
                .keyboardShortcut("z", modifiers: [.command, .shift])
        }
        CommandGroup(after: .pasteboard) {
            Button("Duplicate") { send(#selector(EditResponder.duplicateFrames)) }
                .keyboardShortcut("d")
            Divider()
            Button("Rotate Clockwise") { send(#selector(EditResponder.rotateClockwise)) }
                .keyboardShortcut("r")
            Button("Rotate Counterclockwise") { send(#selector(EditResponder.rotateCounterclockwise)) }
                .keyboardShortcut("l")
        }
    }
}

extension Commands {
    /// Sends a command to whatever has the focus.
    func send(_ command: Selector) {
        NSApp.sendAction(command, to: nil, from: nil)
    }
}

extension View {
    /// Answers the Edit menu, and Esc in crop mode, while this view or something in it has the focus.
    func editCommands(for editor: Editor) -> some View {
        onCommand(#selector(EditResponder.undo)) { editor.undo() }
            .onCommand(#selector(EditResponder.redo)) { editor.redo() }
            .onCommand(#selector(EditResponder.duplicateFrames)) { editor.duplicateSelection() }
            .onCommand(#selector(NSResponder.selectAll)) { editor.selectAll() }
            .onCommand(#selector(EditResponder.rotateClockwise)) { editor.rotateSelection(.clockwise) }
            .onCommand(#selector(EditResponder.rotateCounterclockwise)) { editor.rotateSelection(.counterclockwise) }
            .onDeleteCommand { editor.deleteSelection() }
            .onKeyPress(.escape) {
                guard editor.croppingFrame != nil else { return .ignored }
                editor.endCropping()
                return .handled
            }
    }
}

/// `undo:` and `redo:` are the standard AppKit commands. `duplicate:` would duplicate the whole project instead of a
/// frame when the page does not have the focus.
@objc private protocol EditResponder {
    func undo(_ sender: Any?)
    func redo(_ sender: Any?)
    func duplicateFrames(_ sender: Any?)
    func rotateClockwise(_ sender: Any?)
    func rotateCounterclockwise(_ sender: Any?)
}
