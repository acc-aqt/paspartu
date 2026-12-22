import CollageCore
import SwiftUI

/// Shows what the dragged frames line up with. Only the editor draws this, so it can't end up in an export.
struct SnapGuidesOverlay: View {
    let guides: [SnapGuide]
    let placement: PagePlacement

    private static let color = Color.orange

    var body: some View {
        ZStack(alignment: .topLeading) {
            lines.stroke(Self.color, lineWidth: 1)
            gaps.fill(Self.color.opacity(0.5))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var lines: Path {
        let page = placement.rect
        return Path { path in
            for guide in guides {
                switch guide {
                case .verticalLine(let x):
                    let x = placement.viewPoint(CGPoint(x: x, y: 0)).x
                    path.move(to: CGPoint(x: x, y: page.minY))
                    path.addLine(to: CGPoint(x: x, y: page.maxY))
                case .horizontalLine(let y):
                    let y = placement.viewPoint(CGPoint(x: 0, y: y)).y
                    path.move(to: CGPoint(x: page.minX, y: y))
                    path.addLine(to: CGPoint(x: page.maxX, y: y))
                case .gap:
                    break
                }
            }
        }
    }

    private var gaps: Path {
        Path { path in
            for case .gap(let rect) in guides { path.addRect(placement.viewRect(rect)) }
        }
    }
}
