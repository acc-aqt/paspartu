import CollageCore
import CoreGraphics
import Foundation
import Testing

@MainActor @Suite struct OpenProjectTests {
    let folder: TestFolder
    let editor: Editor
    let package: URL

    /// Saves a project with a red photo in the first frame and a green one in the second.
    init() async throws {
        folder = try TestFolder()
        editor = Editor()
        package = folder.url.appending(path: "Story.paspartu")
        let photos = [try folder.photo("a.png", color: .red), try folder.photo("b.png", color: .green)]
        _ = await editor.importMedia(from: photos, onto: .page)
        try ProjectPackage.save(editor.project, mediaStore: editor.mediaStore, to: package)
    }

    private var projectFile: URL { package.appending(path: "project.json") }

    private func replaceInProjectFile(_ text: String, with replacement: String) throws {
        let old = try String(contentsOf: projectFile, encoding: .utf8)
        try #require(old.contains(text))
        try old.replacingOccurrences(of: text, with: replacement).write(to: projectFile, atomically: true, encoding: .utf8)
    }

    private func savedFile(ofFrame index: Int) throws -> URL {
        package.appending(path: "Media").appending(path: try #require(editor.project.frames[index].media).file)
    }

    @Test(arguments: [0, 2, 99]) func anUnsupportedFormatVersionIsReported(version: Int) throws {
        // Fields a newer version may have changed must not hide the real reason.
        try Data(#"{"formatVersion": \#(version), "frames": "something new"}"#.utf8).write(to: projectFile)

        #expect(throws: ProjectPackageError.unsupportedVersion(version)) { try ProjectPackage.open(package) }
    }

    @Test(arguments: ["", "{", #"{"formatVersion": 1}"#, #"{"frames": []}"#])
    func aDamagedProjectFileIsReported(content: String) throws {
        try Data(content.utf8).write(to: projectFile)

        #expect(throws: ProjectPackageError.damaged) { try ProjectPackage.open(package) }
    }

    @Test func aPackageWithoutAProjectFileIsReportedAsDamaged() throws {
        try FileManager.default.removeItem(at: projectFile)

        #expect(throws: ProjectPackageError.damaged) { try ProjectPackage.open(package) }
    }

    @Test func aProjectSavedBeforeMediaCouldRotateStillOpens() throws {
        let old = try String(contentsOf: projectFile, encoding: .utf8)
        let withoutRotation = old.replacing(/"rotation" : 0,\s*/, with: "")
        try #require(withoutRotation != old)
        try withoutRotation.write(to: projectFile, atomically: true, encoding: .utf8)

        #expect(try ProjectPackage.open(package).project == editor.project)
    }

    @Test func aClipSavedBeforeSoundSettingsExistedStillOpens() async throws {
        _ = await editor.importMedia(from: [try await folder.clip("c.mov", TestClip(sound: TestSound(seconds: 1)))], onto: .page)
        try ProjectPackage.save(editor.project, mediaStore: editor.mediaStore, to: package)
        let old = try String(contentsOf: projectFile, encoding: .utf8)
        let withoutSettings = old.replacing(/"hasSound" : true,\s*/, with: "").replacing(/,\s*"volume" : 1/, with: "")
        try #require(!withoutSettings.contains("hasSound") && !withoutSettings.contains("volume"))
        try withoutSettings.write(to: projectFile, atomically: true, encoding: .utf8)

        #expect(try ProjectPackage.open(package).project == editor.project)
    }

    @Test func aClipSavedBeforeTrimmingExistedPlaysCompletely() async throws {
        _ = await editor.importMedia(from: [try await folder.clip("c.mov")], onto: .page)
        try ProjectPackage.save(editor.project, mediaStore: editor.mediaStore, to: package)
        let old = try String(contentsOf: projectFile, encoding: .utf8)
        let withoutSettings = old.replacing(/"(trimStart|trimEnd|endBehavior)" : [^,\n]*,?\s*/, with: "")
            .replacing(/,(\s*\})/) { $0.output.1 }
        try #require(!withoutSettings.contains("trim") && !withoutSettings.contains("endBehavior"))
        try withoutSettings.write(to: projectFile, atomically: true, encoding: .utf8)

        #expect(try ProjectPackage.open(package).project == editor.project)
    }

    @Test(arguments: ["../project.json", "/etc/hosts", "..", "", ".hidden"])
    func mediaNamesThatPointOutsideThePackageAreReportedAsDamaged(name: String) throws {
        let file = try #require(editor.project.frames[0].media).file
        try replaceInProjectFile(file, with: name)

        #expect(throws: ProjectPackageError.damaged) { try ProjectPackage.open(package) }
    }

    @Test func aMissingMediaFileEmptiesItsFrameAndKeepsTheRest() async throws {
        try FileManager.default.removeItem(at: savedFile(ofFrame: 0))

        let opened = try ProjectPackage.open(package)

        #expect(opened.missingMediaCount == 1)
        #expect(opened.project.frames.map(\.rect) == editor.project.frames.map(\.rect))
        #expect(opened.project.frames[0].media == nil)
        #expect(opened.project.frames[1] == editor.project.frames[1])
        let copy = folder.url.appending(path: "Copy.paspartu")
        try ProjectPackage.save(opened.project, mediaStore: opened.mediaStore, to: copy)
        #expect(try ProjectPackage.open(copy).project == opened.project)
    }
}
