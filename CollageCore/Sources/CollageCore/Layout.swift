import CoreGraphics

public enum Layout: String, Codable, Sendable {
    case stackOf3

    private var rowCount: Int {
        switch self {
        case .stackOf3: 3
        }
    }

    func frameRects(pageSize: CGSize, margin: CGFloat, gap: CGFloat) -> [CGRect] {
        let width = pageSize.width - 2 * margin
        let height = (pageSize.height - 2 * margin - CGFloat(rowCount - 1) * gap) / CGFloat(rowCount)
        return (0..<rowCount).map { row in
            CGRect(x: margin, y: margin + CGFloat(row) * (height + gap), width: width, height: height)
        }
    }
}
