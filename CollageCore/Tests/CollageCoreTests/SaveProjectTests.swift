import CollageCore
import CoreGraphics
import Foundation
import Testing

@MainActor @Suite struct SaveProjectTests {
    let folder: TestFolder
    let editor: Editor
    let package: URL

    init() throws {
        folder = try TestFolder()
        editor = Editor()
        package = folder.url.appending(path: "Story.paspartu")
    }

    private func save(_ editor: Editor, to url: URL) throws {
        try ProjectPackage.save(editor.project, mediaStore: editor.mediaStore, to: url)
    }

    private func open(_ url: URL) throws -> Editor {
        let opened = try ProjectPackage.open(url)
        return Editor(project: opened.project, mediaStore: opened.mediaStore)
    }

    private func exportedPage(of editor: Editor) async throws -> Pixels {
        let output = folder.url.appending(path: "page-\(UUID().uuidString).png")
        try await editor.exportImage(format: .png, scale: .x1, to: output)
        return try Pixels(file: output)
    }

    @Test func aSavedProjectReopensTheSameAfterItsOriginalsAreGone() async throws {
        let photos = [try folder.photo("a.png", color: .red), try folder.photo("b.heic", color: .green)]
        for photo in photos { #expect(await editor.importMedia(from: [photo], onto: .page).isEmpty) }

        try save(editor, to: package)
        for photo in photos { try FileManager.default.removeItem(at: photo) }
        let moved = folder.url.appending(path: "Moved.paspartu")
        try FileManager.default.moveItem(at: package, to: moved)
        let reopened = try open(moved)

        #expect(reopened.project == editor.project)
        let page = try await exportedPage(of: reopened)
        #expect(page[540, 360].isClose(to: .red))
        #expect(page[540, 960].isClose(to: .green))
        #expect(page[540, 1560].isClose(to: .white))
    }

    @Test func savingAgainAddsChangesWithoutRewritingSavedMedia() async throws {
        _ = await editor.importMedia(from: [try folder.photo("a.png", color: .red)], onto: .page)
        try save(editor, to: package)
        editor.mediaStore.use(package: package)
        let saved = editor.mediaStore.url(for: try #require(editor.project.frames[0].media))
        #expect(saved.path.hasPrefix(package.path))
        let before = try FileManager.default.attributesOfItem(atPath: saved.path)

        _ = await editor.importMedia(from: [try folder.photo("b.png", color: .blue)], onto: .page)
        try save(editor, to: package)

        let after = try FileManager.default.attributesOfItem(atPath: saved.path)
        #expect(after[.systemFileNumber] as? Int == before[.systemFileNumber] as? Int)
        #expect(after[.modificationDate] as? Date == before[.modificationDate] as? Date)
        #expect(try open(package).project == editor.project)
        #expect(try await exportedPage(of: open(package))[540, 960].isClose(to: .blue))
    }

    @Test func aSaveThatCannotCopyNewMediaKeepsTheLastVersion() async throws {
        _ = await editor.importMedia(from: [try folder.photo("a.png", color: .red)], onto: .page)
        try save(editor, to: package)
        let lastVersion = editor.project

        _ = await editor.importMedia(from: [try folder.photo("b.png", color: .blue)], onto: .page)
        let unsaved = editor.mediaStore.url(for: try #require(editor.project.frames[1].media))
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: unsaved.path)

        #expect(throws: (any Error).self) { try save(editor, to: package) }
        #expect(try open(package).project == lastVersion)
        #expect(try await exportedPage(of: open(package))[540, 360].isClose(to: .red))
    }

    @Test func aFullDiskKeepsTheLastVersion() async throws {
        let disk = try FullDisk(freeBytes: 100_000)
        let package = disk.url.appending(path: "Story.paspartu")
        try save(editor, to: package)
        let lastVersion = editor.project
        let noise = try folder.photo("noise.png", width: 400, height: 400) { context in
            for x in 0..<400 {
                for y in 0..<400 {
                    let color = RGB(red: .random(in: 0...255), green: .random(in: 0...255), blue: .random(in: 0...255))
                    context.fill(CGRect(x: x, y: y, width: 1, height: 1), with: color)
                }
            }
        }
        #expect(await editor.importMedia(from: [noise], onto: .page).isEmpty)

        #expect(throws: (any Error).self) { try save(editor, to: package) }

        #expect(try open(package).project == lastVersion)
    }

    @Test func mediaThatNoLongerExistsDoesNotStopTheRestFromBeingSaved() async throws {
        _ = await editor.importMedia(from: [try folder.photo("a.png", color: .red)], onto: .page)
        try save(editor, to: package)
        let editor = try open(package)
        let lost = try #require(editor.project.frames[0].media)
        try FileManager.default.removeItem(at: editor.mediaStore.url(for: lost))
        _ = await editor.importMedia(from: [try folder.photo("b.png", color: .blue)], onto: .page)

        try save(editor, to: package)

        let opened = try ProjectPackage.open(package)
        #expect(opened.missingMediaCount == 1)
        #expect(opened.project.frames.map { $0.media?.name } == [nil, "b", nil])
        #expect(try await exportedPage(of: open(package))[540, 960].isClose(to: .blue))
    }

    @Test func aSaveThatCannotWriteTheProjectKeepsTheLastVersion() async throws {
        _ = await editor.importMedia(from: [try folder.photo("a.png", color: .red)], onto: .page)
        try save(editor, to: package)
        let lastVersion = editor.project
        _ = await editor.importMedia(from: [try folder.photo("b.png", color: .blue)], onto: .page)

        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: package.path)
        #expect(throws: (any Error).self) { try save(editor, to: package) }
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: package.path)

        #expect(try open(package).project == lastVersion)
        try save(editor, to: package)
        #expect(try open(package).project == editor.project)
    }

    @Test func everyChangeIsReportedForSavingButNothingElseIs() async throws {
        var reported: [Project] = []
        editor.projectDidChange = { reported.append($0) }

        _ = await editor.importMedia(from: [try folder.file("notes.txt", containing: Data("x".utf8))], onto: .page)
        #expect(reported.isEmpty)
        _ = await editor.importMedia(from: [try folder.photo("a.png")], onto: .page)

        #expect(reported == [editor.project])
    }

    @Test func undoWorksAcrossSavesAndIsSavedToo() async throws {
        let frame = editor.project.frames[0].id
        _ = await editor.importMedia(from: [try folder.photo("old.png", color: .red)], onto: .frame(frame))
        try save(editor, to: package)
        editor.mediaStore.use(package: package)
        _ = await editor.importMedia(from: [try folder.photo("new.png", color: .blue)], onto: .frame(frame))
        try save(editor, to: package)
        var reported: Project?
        editor.projectDidChange = { reported = $0 }

        editor.undo()

        #expect(reported == editor.project)
        try save(editor, to: package)
        #expect(try await exportedPage(of: open(package))[540, 360].isClose(to: .red))
        editor.redo()
        #expect(try await exportedPage(of: editor)[540, 360].isClose(to: .blue))
    }
}
