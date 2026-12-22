import CollageCore
import SwiftUI

extension View {
    /// Arrow keys move the selected frames by 1 pixel, or 10 with Shift, while this view has the focus.
    func nudgesFrames(of editor: Editor) -> some View {
        onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow], phases: [.down, .repeat]) { press in
            guard !editor.selection.isEmpty, press.modifiers.isDisjoint(with: [.command, .option, .control]) else {
                return .ignored
            }
            let step: CGFloat = press.modifiers.contains(.shift) ? 10 : 1
            editor.nudgeSelection(by: distance(for: press.key, step: step), isRepeat: press.phase == .repeat)
            return .handled
        }
    }

    private func distance(for key: KeyEquivalent, step: CGFloat) -> CGSize {
        switch key {
        case .leftArrow: CGSize(width: -step, height: 0)
        case .rightArrow: CGSize(width: step, height: 0)
        case .upArrow: CGSize(width: 0, height: -step)
        case .downArrow: CGSize(width: 0, height: step)
        default: .zero
        }
    }
}
