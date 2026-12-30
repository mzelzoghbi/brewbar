import SwiftUI

/// The drawn line icons, in a 24 x 24 box. The strings come from `P` in the design file.
enum LineIcon: String, CaseIterable, Sendable {
    case battery = "M3 8h14a2 2 0 0 1 2 2v4a2 2 0 0 1-2 2H3a2 2 0 0 1-2-2v-4a2 2 0 0 1 2-2ZM22.5 11v2M5 11v2M8.5 11v2M12 11v2"
    case memory = "M3 7h18v9H3ZM6 16v3M10 16v3M14 16v3M18 16v3M7.5 10v3M12 10v3M16.5 10v3"
    case processor = "M6 6h12v12H6ZM10 10h4v4h-4ZM9 2v4M15 2v4M9 18v4M15 18v4M2 9h4M2 15h4M18 9h4M18 15h4"
    case storage = "M4 5h16l2 9v5H2v-5ZM2 14h20M17.5 16.7h.01"
    case back = "m14.5 5-7 7 7 7"
    case settings = "M4 7h9M17 7h3M4 17h3M11 17h9M15 5v4M9 15v4"
    case window = "M3 5h18v14H3ZM3 9h18"
}

struct LineIconView: View {
    let icon: LineIcon
    var size: CGFloat = 16

    private struct Drawing: Shape {
        let path: Path
        func path(in rect: CGRect) -> Path {
            path.applying(CGAffineTransform(scaleX: rect.width / 24, y: rect.height / 24))
        }
    }

    var body: some View {
        Drawing(path: Path(SVGPath.parse(icon.rawValue)))
            .stroke(style: StrokeStyle(lineWidth: 1.7 * size / 24, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
