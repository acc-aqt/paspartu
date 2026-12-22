import CollageCore
import SwiftUI

/// The dark area around the page. Files dropped anywhere on it go to the frame under the pointer, or to the page.
struct Workspace: View {
    let editor: Editor
    let importMedia: ([URL], ImportTarget) -> Void
    let receiveMedia: (MediaTransfer, ImportTarget) -> Void
    let chooseFromApplePhotos: (ImportTarget) -> Void

    @AppStorage(SafeAreas.visibilityKey) private var showsSafeAreas = false
    @State private var dropTarget: ImportTarget?
    @FocusState private var isFocused: Bool

    private static let padding: CGFloat = 32

    var body: some View {
        GeometryReader { geometry in
            let page = PagePlacement(
                pageSize: editor.project.pageSize,
                in: CGRect(origin: .zero, size: geometry.size).insetBy(dx: Self.padding, dy: Self.padding))
            ZStack(alignment: .topLeading) {
                Color(white: 0.13)
                PageView(editor: editor, placement: page)
                FrameMenus(project: editor.project, placement: page, chooseFromApplePhotos: chooseFromApplePhotos)
                if showsSafeAreas {
                    SafeAreasOverlay(page: page.rect)
                }
                CropOverlay(editor: editor, placement: page, size: geometry.size)
                SelectionOverlay(editor: editor, placement: page)
                SnapGuidesOverlay(guides: editor.snapGuides, placement: page)
                DropHighlight(project: editor.project, target: dropTarget, placement: page)
            }
            .arrangesFrames(of: editor, placement: page) { isFocused = true }
            .onDrop(of: MediaDrop.acceptedTypes, delegate: MediaDrop(
                target: $dropTarget, targetAt: { editor.project.importTarget(at: page.pagePoint($0), fileCount: $1) },
                importMedia: importMedia, receiveMedia: receiveMedia))
        }
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
        .nudgesFrames(of: editor)
        .defaultFocus($isFocused, true)
        .onKeyPress(.escape) {
            guard editor.croppingFrame != nil else { return .ignored }
            editor.endCropping()
            return .handled
        }
    }
}

private struct DropHighlight: View {
    let project: Project
    let target: ImportTarget?
    let placement: PagePlacement

    var body: some View {
        if let target {
            let rect = placement.viewRect(pageRect(of: target))
            Rectangle()
                .strokeBorder(Color.accentColor, lineWidth: 3)
                .frame(width: rect.width, height: rect.height)
                .offset(x: rect.minX, y: rect.minY)
                .allowsHitTesting(false)
        }
    }

    private func pageRect(of target: ImportTarget) -> CGRect {
        switch target {
        case .frame(let id): project.frames.first { $0.id == id }?.rect ?? .zero
        case .page: CGRect(origin: .zero, size: project.pageSize)
        }
    }
}
