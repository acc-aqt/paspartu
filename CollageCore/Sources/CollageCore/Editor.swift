import Foundation
import Observation

/// Holds one open project. The interface shows its state and sends it actions.
@MainActor @Observable public final class Editor {
    /// The part that is saved. It also changes during a drag, before the undo step is complete.
    public private(set) var project: Project {
        didSet {
            select(selection)
            if project != oldValue { projectDidChange?(project) }
        }
    }
    /// Called right after every change, including undo, so that the document can save it.
    @ObservationIgnored public var projectDidChange: ((Project) -> Void)?
    /// The frames that editing commands work on. Not saved, and not part of the undo history.
    public internal(set) var selection: Set<Frame.ID> = []
    /// The selected frame whose media is being cropped, if any. Not saved either.
    public internal(set) var croppingFrame: Frame.ID?
    /// What the current drag lines up with. Empty when nothing is dragged.
    public internal(set) var snapGuides: [SnapGuide] = []
    /// The trim point being dragged, if any.
    public internal(set) var activeTrim: ActiveTrim?
    @ObservationIgnored public let mediaStore: MediaStore
    private(set) var history = History()
    @ObservationIgnored var activeDrag: ActiveDrag?
    @ObservationIgnored var spacingDrag: SpacingDrag?
    @ObservationIgnored var activeCropGesture: ActiveCropGesture?
    /// The step of the last nudge, which a held key continues.
    @ObservationIgnored var nudgeStep: EditStep?
    /// The step of the last background change, which the next one continues.
    @ObservationIgnored var backgroundStep: EditStep?

    public init(project: Project = Project(), mediaStore: MediaStore = MediaStore()) {
        self.project = project
        self.mediaStore = mediaStore
    }

    /// Every action is an undo step of its own, and ends the open one.
    public func perform(_ action: EditAction) {
        perform([action])
    }

    /// Applies several actions as one undo step.
    public func perform(_ actions: [EditAction]) {
        endStep()
        let old = project
        apply(actions)
        history.record(from: old, to: project)
    }

    /// Without a step, the action is one of its own. If the step has ended this does nothing, so that the rest of a
    /// drag doesn't change what came after it.
    public func perform(_ action: EditAction, in step: EditStep?) {
        guard let step else { return perform(action) }
        if history.isOpen(step) { apply([action]) }
    }

    /// Only for changes that belong to the open step.
    func apply(_ actions: [EditAction]) {
        var changed = project
        for action in actions { changed.apply(action) }
        if changed != project { project = changed }
    }
}

// MARK: - Undo

extension Editor {
    public var canUndo: Bool { !history.past.isEmpty || history.hasOpenChanges(at: project) }
    public var canRedo: Bool { !history.future.isEmpty && !history.hasOpenChanges(at: project) }

    /// Makes everything performed in this step one undo step, for a drag or a slider.
    @discardableResult public func beginStep() -> EditStep {
        endStep()
        return history.beginStep(from: project)
    }

    /// The same step if it is still open, or else a new one.
    func continuedStep(_ step: EditStep?) -> EditStep {
        if let step, history.isOpen(step) { return step }
        return beginStep()
    }

    /// Does nothing if the step has already ended.
    public func endStep(_ step: EditStep) {
        if history.isOpen(step) { endStep() }
    }

    /// Ends the open step, if there is one, together with the drag or gesture it belongs to.
    func endStep() {
        activeDrag = nil
        spacingDrag = nil
        activeCropGesture = nil
        if !snapGuides.isEmpty { snapGuides = [] }
        if activeTrim != nil { activeTrim = nil }
        history.endStep(at: project)
    }

    public func undo() {
        endStep()
        if let previous = history.undo(from: project) { project = previous }
    }

    public func redo() {
        endStep()
        if let next = history.redo(from: project) { project = next }
    }
}
