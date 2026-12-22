import CollageCore
import CoreGraphics
import Foundation
import Testing

@Suite struct NewProjectTests {
    @Test func opensWithAnEmptyStackOfThreeOnAWhitePage() {
        let project = Project()

        #expect(project.pageSize == CGSize(width: 1080, height: 1920))
        #expect(project.background == PageColor(red: 1, green: 1, blue: 1))
        #expect(project.margin == 68)
        #expect(project.gap == 16)
        #expect(project.layout == .stackOf3)
        #expect(project.frames.map(\.rect) == [
            CGRect(x: 68, y: 68, width: 944, height: 584),
            CGRect(x: 68, y: 668, width: 944, height: 584),
            CGRect(x: 68, y: 1268, width: 944, height: 584),
        ])
        #expect(project.frames.allSatisfy { $0.media == nil })
    }

    @Test func survivesEncodingAndDecoding() throws {
        let project = Project()

        let decoded = try JSONDecoder().decode(Project.self, from: JSONEncoder().encode(project))

        #expect(decoded == project)
    }
}
