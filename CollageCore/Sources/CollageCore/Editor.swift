import Foundation
import Observation

/// Holds one open project. The interface shows its state and sends it actions.
@MainActor @Observable public final class Editor {
    public private(set) var project: Project {
        didSet {
            if project != oldValue { projectDidChange?(project) }
        }
    }
    /// Called right after every change, including undo, so that the document can save it.
    @ObservationIgnored public var projectDidChange: ((Project) -> Void)?
    @ObservationIgnored public let mediaStore: MediaStore

    public init(project: Project = Project(), mediaStore: MediaStore = MediaStore()) {
        self.project = project
        self.mediaStore = mediaStore
    }

    public func perform(_ action: EditAction) {
        project.apply(action)
    }

    public func exportImage(format: ImageFormat, scale: ImageScale, to url: URL) async throws {
        try await ImageExport(project: project, mediaStore: mediaStore, format: format, scale: scale).write(to: url)
    }
}
