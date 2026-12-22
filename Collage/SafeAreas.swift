import SwiftUI

/// Roughly how much of a story Instagram covers at each edge, as fractions of the page.
///
/// Source: Meta Ads Guide, Instagram Stories, read on 2026-12-22. It asks to keep about 14% of the top, 35% of the
/// bottom and 6% of each side free. That is written for ads, so stories without a call to action are covered less.
/// https://www.facebook.com/business/ads-guide/update/image/instagram-story
enum SafeAreas {
    static let top = 0.14
    static let bottom = 0.35
    static let side = 0.06

    /// The view setting that shows the overlay. It is not part of a project.
    static let visibilityKey = "showsSafeAreas"

    static func uncovered(of page: CGRect) -> CGRect {
        CGRect(
            x: page.minX + page.width * side, y: page.minY + page.height * top,
            width: page.width * (1 - 2 * side), height: page.height * (1 - top - bottom))
    }
}

/// Shades what Instagram roughly covers. Only the editor draws this, so it can't end up in an export.
struct SafeAreasOverlay: View {
    let page: CGRect

    var body: some View {
        let uncovered = SafeAreas.uncovered(of: page)
        ZStack(alignment: .topLeading) {
            Path { path in
                path.addRect(page)
                path.addRect(uncovered)
            }
            .fill(.pink.opacity(0.25), style: FillStyle(eoFill: true))
            Path(uncovered)
                .stroke(.pink, style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
            Text("Safe Areas (Approximate)")
                .font(.caption)
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(.black.opacity(0.6), in: .capsule)
                .frame(width: page.width, height: uncovered.minY - page.minY)
                .offset(x: page.minX, y: page.minY)
        }
        .allowsHitTesting(false)
    }
}

struct SafeAreasToggle: View {
    @AppStorage(SafeAreas.visibilityKey) private var isOn = false

    var body: some View {
        Toggle("Safe Areas (Approximate)", systemImage: "rectangle.dashed", isOn: $isOn)
            .help("Show roughly where Instagram covers a story. Never exported.")
    }
}

struct ViewCommands: Commands {
    var body: some Commands {
        CommandGroup(before: .toolbar) {
            SafeAreasToggle()
            SidePanelToggle()
            Divider()
        }
    }
}
