import CollageCore
import CoreGraphics
import Foundation
import Testing

@MainActor @Suite struct BackgroundTests {
    let editor = Editor()

    private let red = PageColor(red: 1, green: 0, blue: 0)
    private let blue = PageColor(red: 0, green: 0, blue: 1)
    private let pink = PageColor(red: 1, green: 0.6, blue: 0.8)

    @Test func theExportHasTheChosenBackground() async throws {
        let folder = try TestFolder()
        editor.changeBackground(to: PageColor(red: 0.2, green: 0.4, blue: 0.6))

        let output = folder.url.appending(path: "page.png")
        try await editor.exportImage(format: .png, scale: .x1, to: output)

        #expect(try Pixels(file: output)[20, 20].isClose(to: RGB(red: 51, green: 102, blue: 153), tolerance: 1))
    }

    @Test func oneVisitToTheColorPickerIsOneStep() {
        for color in [red, pink, blue] { editor.changeBackground(to: color) }

        editor.undo()

        #expect(editor.project.background == .white)
        #expect(!editor.canUndo)
    }

    @Test func theNextVisitIsANewStep() {
        editor.changeBackground(to: red)
        editor.endBackgroundChange()
        editor.changeBackground(to: blue)

        editor.undo()

        #expect(editor.project.background == red)
    }

    @Test func anotherEditInBetweenStaysSeparate() {
        editor.changeBackground(to: red)
        editor.perform(.setSpacing(.gap, to: 30))
        editor.changeBackground(to: blue)

        editor.undo()
        #expect(editor.project.background == red)
        #expect(editor.project.gap == 30)
        editor.undo()
        #expect(editor.project.gap == 16)
        #expect(editor.project.background == red)
    }

    @Test func changingAfterUndoIsANewStep() {
        editor.changeBackground(to: red)
        editor.undo()
        editor.changeBackground(to: blue)

        editor.undo()

        #expect(editor.project.background == .white)
    }

    @Test func choosingTheCurrentColorDoesNotJoinTheNextOneToAnotherStep() {
        editor.perform(.setSpacing(.gap, to: 30))
        editor.changeBackground(to: .white)
        editor.changeBackground(to: red)

        editor.undo()

        #expect(editor.project.background == .white)
        #expect(editor.project.gap == 30)
    }

    @Test func returningToTheFirstColorLeavesNothingToUndo() {
        editor.changeBackground(to: red)
        editor.changeBackground(to: .white)
        #expect(!editor.canUndo)

        editor.changeBackground(to: blue)
        editor.undo()
        #expect(editor.project.background == .white)
    }

    // MARK: Color spaces

    @Test func colorsFromOtherSpacesBecomeSRGB() throws {
        let p3 = try #require(CGColorSpace(name: CGColorSpace.displayP3))
        // sRGB (200, 100, 50) expressed in Display P3.
        let color = try #require(CGColor(colorSpace: p3, components: [0.7327, 0.4150, 0.2452, 1]))
        let converted = try #require(PageColor(color))

        #expect(abs(converted.red * 255 - 200) <= 1)
        #expect(abs(converted.green * 255 - 100) <= 1)
        #expect(abs(converted.blue * 255 - 50) <= 1)
    }

    @Test func colorsOutsideSRGBAreLimitedToIt() throws {
        let p3 = try #require(CGColorSpace(name: CGColorSpace.displayP3))
        let color = try #require(CGColor(colorSpace: p3, components: [0, 1, 0, 1]))

        #expect(PageColor(color) == PageColor(red: 0, green: 1, blue: 0))
    }

    @Test func greyColorsWork() {
        #expect(PageColor(CGColor(gray: 1, alpha: 1)) == .white)
        #expect(PageColor(CGColor(gray: 0, alpha: 1)) == PageColor(red: 0, green: 0, blue: 0))
    }

    /// The picker sends its color back after undo, which must not become a new change.
    @Test(arguments: [0.1, 0.337, 0.9])
    func aColorSurvivesTheWayToThePickerAndBack(value: Double) throws {
        let color = try #require(PageColor(CGColor(srgbRed: value, green: 0.5, blue: 1 - value, alpha: 1)))

        #expect(PageColor(color.cgColor) == color)
    }
}
