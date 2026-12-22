import CollageCore
import SwiftUI

/// Arrange menu. Like the Edit menu, it works on whatever has the focus.
struct ArrangeCommands: Commands {
    var body: some Commands {
        CommandMenu("Arrange") {
            Button("Bring Forward") { send(#selector(ArrangeResponder.bringForward)) }
                .keyboardShortcut("f", modifiers: [.command, .option, .shift])
            Button("Bring to Front") { send(#selector(ArrangeResponder.bringToFront)) }
                .keyboardShortcut("f", modifiers: [.command, .shift])
            Button("Send Backward") { send(#selector(ArrangeResponder.sendBackward)) }
                .keyboardShortcut("b", modifiers: [.command, .option, .shift])
            Button("Send to Back") { send(#selector(ArrangeResponder.sendToBack)) }
                .keyboardShortcut("b", modifiers: [.command, .shift])
        }
    }
}

extension View {
    /// Answers the Arrange menu while this view or something in it has the focus.
    func arrangeCommands(for editor: Editor) -> some View {
        onCommand(#selector(ArrangeResponder.bringForward)) { editor.moveSelection(.forward) }
            .onCommand(#selector(ArrangeResponder.bringToFront)) { editor.moveSelection(.toFront) }
            .onCommand(#selector(ArrangeResponder.sendBackward)) { editor.moveSelection(.backward) }
            .onCommand(#selector(ArrangeResponder.sendToBack)) { editor.moveSelection(.toBack) }
    }
}

@objc private protocol ArrangeResponder {
    func bringForward(_ sender: Any?)
    func bringToFront(_ sender: Any?)
    func sendBackward(_ sender: Any?)
    func sendToBack(_ sender: Any?)
}
