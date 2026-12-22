import CollageCore
import CoreGraphics
import Foundation
import Testing

@MainActor @Suite struct LayoutTests {
    let folder: TestFolder
    let editor = Editor()

    init() throws {
        folder = try TestFolder()
    }

    /// Fills the first frames of the page. The n-th photo is n × 10 px wide, which `widths` shows.
    private func addPhotos(_ count: Int) async throws {
        for number in 1...count {
            let photo = try folder.photo("\(number).png", width: number * 10, height: 10)
            _ = await editor.importMedia(from: [photo], onto: .page)
        }
    }

    /// Which photo each frame shows, from the back to the front. 0 stands for an empty frame.
    private var photos: [Int] { editor.project.photoNumbers }

    private var rects: [CGRect] { editor.project.frames.map(\.rect) }

    // MARK: Arrangement

    @Test(arguments: [
        (Layout.stackOf2, [
            CGRect(x: 68, y: 68, width: 944, height: 884), CGRect(x: 68, y: 968, width: 944, height: 884),
        ]),
        (.stackOf3, [
            CGRect(x: 68, y: 68, width: 944, height: 584), CGRect(x: 68, y: 668, width: 944, height: 584),
            CGRect(x: 68, y: 1268, width: 944, height: 584),
        ]),
        (.stackOf4, [
            CGRect(x: 68, y: 68, width: 944, height: 434), CGRect(x: 68, y: 518, width: 944, height: 434),
            CGRect(x: 68, y: 968, width: 944, height: 434), CGRect(x: 68, y: 1418, width: 944, height: 434),
        ]),
        (.grid2x2, [
            CGRect(x: 68, y: 68, width: 464, height: 884), CGRect(x: 548, y: 68, width: 464, height: 884),
            CGRect(x: 68, y: 968, width: 464, height: 884), CGRect(x: 548, y: 968, width: 464, height: 884),
        ]),
        (.wideAboveTwo, [
            CGRect(x: 68, y: 68, width: 944, height: 884),
            CGRect(x: 68, y: 968, width: 464, height: 884), CGRect(x: 548, y: 968, width: 464, height: 884),
        ]),
        (.twoAboveWide, [
            CGRect(x: 68, y: 68, width: 464, height: 884), CGRect(x: 548, y: 68, width: 464, height: 884),
            CGRect(x: 68, y: 968, width: 944, height: 884),
        ]),
    ])
    func aLayoutArrangesTheFramesInRows(layout: Layout, expected: [CGRect]) {
        editor.perform(.applyLayout(layout))

        #expect(editor.project.layout == layout)
        #expect(rects == expected)
    }

    @Test(arguments: Layout.allCases)
    func framesLandOnWholePixelsWhileMarginsAndGapsStayExact(layout: Layout) throws {
        let editor = Editor(project: try Project().with(margin: 61, gap: 13))

        editor.perform(.applyLayout(layout))

        let rects = editor.project.frames.map(\.rect)
        #expect(rects.allSatisfy { $0 == $0.integral })
        #expect(rects.reduce(CGRect.null) { $0.union($1) } == CGRect(x: 61, y: 61, width: 958, height: 1798))
        for (index, rect) in rects.enumerated() {
            for other in rects[(index + 1)...] {
                let distance = other.minY > rect.minY ? other.minY - rect.maxY : other.minX - rect.maxX
                #expect(distance == 13 || other.minY > rect.maxY + 13)
            }
        }
        #expect(Set(rects.map(\.height)).max()! - Set(rects.map(\.height)).min()! <= 1)
    }

    // MARK: Switching

    @Test func mediaMovesOverInOrder() async throws {
        try await addPhotos(3)

        editor.perform(.applyLayout(.stackOf4))
        #expect(photos == [1, 2, 3, 0])

        editor.perform(.applyLayout(.twoAboveWide))
        #expect(photos == [1, 2, 3])
    }

    @Test func theOrderIsTheOneSeenOnThePage() async throws {
        try await addPhotos(3)
        let frames = editor.project.frames
        // Swaps the top and bottom photos by hand, a little inexactly.
        editor.perform(.setFrameRects([
            frames[0].id: frames[2].rect.offsetBy(dx: 5, dy: -7), frames[2].id: frames[0].rect.offsetBy(dx: -3, dy: 4),
        ]))

        editor.perform(.applyLayout(.wideAboveTwo))

        #expect(photos == [3, 2, 1])
    }

    @Test func framesSideBySideAreReadFromLeftToRight() async throws {
        editor.perform(.applyLayout(.grid2x2))
        try await addPhotos(4)
        let right = editor.project.frames[1]
        editor.perform(.setFrameRects([right.id: right.rect.offsetBy(dx: 0, dy: -30)]))

        editor.perform(.applyLayout(.stackOf4))

        #expect(photos == [1, 2, 3, 4])
    }

    @Test func emptyFramesAreRemovedBeforeAnyMedia() async throws {
        try await addPhotos(3)
        editor.perform(.applyLayout(.stackOf4))
        editor.perform(.deleteFrames([editor.project.frames[1].id]))
        #expect(photos == [1, 3, 0])

        #expect(editor.project.mediaLost(by: .stackOf2).isEmpty)
        editor.perform(.applyLayout(.stackOf2))

        #expect(photos == [1, 3])
    }

    @Test func emptyFramesKeepTheirPlaceIfThereIsRoom() async throws {
        let photo = try folder.photo("a.png", width: 10, height: 10)
        _ = await editor.importMedia(from: [photo], onto: .frame(editor.project.frames[1].id))

        editor.perform(.applyLayout(.stackOf4))

        #expect(photos == [0, 1, 0, 0])
    }

    @Test func aSmallerLayoutSaysWhichMediaItWouldRemove() async throws {
        try await addPhotos(3)
        let media = editor.project.frames.compactMap(\.media)

        #expect(editor.project.mediaLost(by: .stackOf2) == [media[2]])
        #expect(editor.project.mediaLost(by: .stackOf4).isEmpty)
        editor.perform(.applyLayout(.stackOf2))

        #expect(photos == [1, 2])
    }

    @Test func pickingTheCurrentLayoutAgainRestoresEqualFrames() async throws {
        try await addPhotos(3)
        let before = editor.project
        editor.perform(.setFrameRects([
            before.frames[1].id: CGRect(x: 100, y: 700, width: 500, height: 300),
        ]))

        editor.perform(.applyLayout(.stackOf3))

        #expect(editor.project == before)
    }

    @Test func aLayoutIsOneUndoStep() async throws {
        try await addPhotos(3)
        let before = editor.project

        editor.perform(.applyLayout(.stackOf2))
        editor.undo()

        #expect(editor.project == before)
    }

    /// The glossary's rule for rows: they share more than half of the shorter one's height.
    @Test func aTallFrameIsReadTogetherWithAShortOneBesideIt() async throws {
        editor.perform(.applyLayout(.stackOf2))
        _ = await editor.importMedia(from: [
            try folder.photo("1.png", width: 10, height: 10), try folder.photo("2.png", width: 20, height: 10),
        ], onto: .page)
        let frames = editor.project.frames
        editor.perform(.setFrameRects([
            frames[0].id: CGRect(x: 68, y: 100, width: 400, height: 1200),
            frames[1].id: CGRect(x: 500, y: 68, width: 400, height: 300),
        ]))

        editor.perform(.applyLayout(.stackOf2))

        #expect(editor.project.photoNumbers == [1, 2])
    }
}
