import Foundation

/// Several changes that are undone together, such as those of a drag. Any other change to the project ends it, and
/// from then on it changes nothing.
public struct EditStep: Equatable, Sendable {
    private let id = UUID()
}

/// The project's earlier and undone states. It lives only as long as the project is open and is never saved.
struct History {
    private(set) var past: [Project] = []
    private(set) var future: [Project] = []
    private var open: (step: EditStep, start: Project)?

    /// Everything that changes until `endStep` is undone together.
    mutating func beginStep(from project: Project) -> EditStep {
        let step = EditStep()
        open = (step, project)
        return step
    }

    mutating func endStep(at project: Project) {
        guard let start = open?.start else { return }
        open = nil
        record(from: start, to: project)
    }

    func isOpen(_ step: EditStep) -> Bool { open?.step == step }

    /// Whether the open step has changed anything so far.
    func hasOpenChanges(at project: Project) -> Bool {
        open.map { $0.start != project } ?? false
    }

    /// Records a finished change.
    mutating func record(from old: Project, to new: Project) {
        guard old != new else { return }
        past.append(old)
        future = []
    }

    mutating func undo(from project: Project) -> Project? {
        guard let previous = past.popLast() else { return nil }
        future.append(project)
        return previous
    }

    mutating func redo(from project: Project) -> Project? {
        guard let next = future.popLast() else { return nil }
        past.append(project)
        return next
    }
}
