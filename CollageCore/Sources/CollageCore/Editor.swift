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
    @ObservationIgnored public let mediaStore: MediaStore
    private(set) var history = History()
    @ObservationIgnored var activeDrag: ActiveDrag?
    @ObservationIgnored var spacingDrag: SpacingDrag?
    @ObservationIgnored var activeCropGesture: ActiveCropGesture?
    /// The project right after the last nudge. A held key continues that step only if nothing else changed since.
    @ObservationIgnored var lastNudge: Project?
    /// The project right after the last background change. The next one continues that step in the same way.
    @ObservationIgnored var lastBackgroundChange: Project?

    public init(project: Project = Project(), mediaStore: MediaStore = MediaStore()) {
        self.project = project
        self.mediaStore = mediaStore
    }

    public func perform(_ action: EditAction) {
        perform([action])
    }

    /// Applies several actions as one undo step.
    public func perform(_ actions: [EditAction]) {
        perform(actions, joiningLastStep: false)
    }

    /// Forgets the last step if it leads back to where it started.
    func dropLastStepIfEmpty() -> Bool { history.dropLastStepIfEmpty(at: project) }

    func perform(_ actions: [EditAction], joiningLastStep: Bool) {
        var changed = project
        for action in actions { changed.apply(action) }
        guard changed != project else { return }
        if !joiningLastStep { history.record(from: project, to: changed) }
        project = changed
    }

    public func exportImage(format: ImageFormat, scale: ImageScale, to url: URL) async throws {
        try await ImageExport(project: project, mediaStore: mediaStore, format: format, scale: scale).write(to: url)
    }
}

// MARK: - Undo

extension Editor {
    public var canUndo: Bool { !history.past.isEmpty || history.isStepOpen }
    public var canRedo: Bool { !history.future.isEmpty }

    /// Makes everything performed until `endStep` one undo step, for a drag or a slider.
    public func beginStep() {
        endStep()
        history.beginStep(from: project)
    }

    public func endStep() {
        history.endStep(at: project)
    }

    public func undo() {
        endGestures()
        endStep()
        if let previous = history.undo(from: project) { project = previous }
    }

    public func redo() {
        endGestures()
        endStep()
        if let next = history.redo(from: project) { project = next }
    }
}
