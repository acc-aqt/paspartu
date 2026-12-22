import AppKit

/// Asks before media that is still being added gets lost.
enum StopImportAlert {
    static func forClosing() -> NSAlert {
        alert(
            consequence: String(localized: "If you close the window now, it will be missing from the project."),
            stopTitle: String(localized: "Stop Adding and Close"), keepTitle: String(localized: "Keep Open"))
    }

    static func forQuitting() -> NSAlert {
        alert(
            consequence: String(localized: "If you quit now, it will be missing from the project."),
            stopTitle: String(localized: "Stop Adding and Quit"), keepTitle: String(localized: "Don’t Quit"))
    }

    /// Tells AppKit that the user wants to go on. It asks documents and their controller with the same kind of selector,
    /// which Swift can't call directly.
    static func refuse(_ sender: AnyObject, delegate: Any?, selector: Selector?, contextInfo: UnsafeMutableRawPointer?) {
        typealias Answer = @convention(c) (AnyObject, Selector, AnyObject, Bool, UnsafeMutableRawPointer?) -> Void
        guard let selector, let delegate = delegate as AnyObject?, let method = delegate.method(for: selector) else { return }
        unsafeBitCast(method, to: Answer.self)(delegate, selector, sender, false, contextInfo)
    }

    /// The first button is the default, and answers with `.alertFirstButtonReturn`.
    private static func alert(consequence: String, stopTitle: String, keepTitle: String) -> NSAlert {
        let alert = NSAlert()
        alert.messageText = String(localized: "Media is still being added")
        alert.informativeText = consequence
        alert.addButton(withTitle: keepTitle)
        alert.addButton(withTitle: stopTitle).hasDestructiveAction = true
        return alert
    }
}
