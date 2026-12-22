/// The project's earlier and undone states. It lives only as long as the project is open and is never saved.
struct History {
    private(set) var past: [Project] = []
    private(set) var future: [Project] = []
    private var stepStart: Project?

    var isStepOpen: Bool { stepStart != nil }

    /// Everything that changes until `endStep` is undone together.
    mutating func beginStep(from project: Project) {
        stepStart = project
    }

    mutating func endStep(at project: Project) {
        guard let start = stepStart else { return }
        stepStart = nil
        record(from: start, to: project)
    }

    /// Records a finished change, unless it is part of an open step.
    mutating func record(from old: Project, to new: Project) {
        guard !isStepOpen, old != new else { return }
        past.append(old)
        future = []
    }

    mutating func dropLastStepIfEmpty(at project: Project) -> Bool {
        guard !isStepOpen, past.last == project else { return false }
        past.removeLast()
        return true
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
