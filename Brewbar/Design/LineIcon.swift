import SwiftUI

/// The drawn line icons, in a 24 x 24 box. The strings come from `P` in the design file.
enum LineIcon: String, CaseIterable, Sendable {
    case battery = "M3 8h14a2 2 0 0 1 2 2v4a2 2 0 0 1-2 2H3a2 2 0 0 1-2-2v-4a2 2 0 0 1 2-2ZM22.5 11v2M5 11v2M8.5 11v2M12 11v2"
    case memory = "M3 7h18v9H3ZM6 16v3M10 16v3M14 16v3M18 16v3M7.5 10v3M12 10v3M16.5 10v3"
    case processor = "M6 6h12v12H6ZM10 10h4v4h-4ZM9 2v4M15 2v4M9 18v4M15 18v4M2 9h4M2 15h4M18 9h4M18 15h4"
    case storage = "M4 5h16l2 9v5H2v-5ZM2 14h20M17.5 16.7h.01"
    case back = "m14.5 5-7 7 7 7"
    case settings = "M10.36 4.89L10.54 2.21A9.9 9.9 0 0 1 13.46 2.21L13.64 4.89A7.3 7.3 0 0 1 15.87 5.81L17.89 4.04A9.9 9.9 0 0 1 19.96 6.11L18.19 8.13A7.3 7.3 0 0 1 19.11 10.36L21.79 10.54A9.9 9.9 0 0 1 21.79 13.46L19.11 13.64A7.3 7.3 0 0 1 18.19 15.87L19.96 17.89A9.9 9.9 0 0 1 17.89 19.96L15.87 18.19A7.3 7.3 0 0 1 13.64 19.11L13.46 21.79A9.9 9.9 0 0 1 10.54 21.79L10.36 19.11A7.3 7.3 0 0 1 8.13 18.19L6.11 19.96A9.9 9.9 0 0 1 4.04 17.89L5.81 15.87A7.3 7.3 0 0 1 4.89 13.64L2.21 13.46A9.9 9.9 0 0 1 2.21 10.54L4.89 10.36A7.3 7.3 0 0 1 5.81 8.13L4.04 6.11A9.9 9.9 0 0 1 6.11 4.04L8.13 5.81A7.3 7.3 0 0 1 10.36 4.89ZM15.1 12A3.1 3.1 0 1 1 8.9 12A3.1 3.1 0 1 1 15.1 12Z"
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
