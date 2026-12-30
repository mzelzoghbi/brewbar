import SwiftUI

/// The drawn line icons, in a 24 x 24 box. The strings come from `P` in the design file.
enum LineIcon: String, CaseIterable, Sendable {
    case battery = "M3 8h14a2 2 0 0 1 2 2v4a2 2 0 0 1-2 2H3a2 2 0 0 1-2-2v-4a2 2 0 0 1 2-2ZM22.5 11v2M5 11v2M8.5 11v2M12 11v2"
    case wifi = "M2 9a15 15 0 0 1 20 0M5.5 13a10 10 0 0 1 13 0M9 16.7a5 5 0 0 1 6 0M12 20h.01"
    case bluetooth = "m7 7 10 10-5 4V3l5 4L7 17"
    case sound = "M4 9v6h4l5 4V5L8 9ZM16.5 9a4.5 4.5 0 0 1 0 6M19 6.5a8 8 0 0 1 0 11"
    case network = "M8 20V5M4 9l4-4 4 4M16 4v15M12 15l4 4 4-4"
    case microphone = "M12 3a3 3 0 0 1 3 3v5a3 3 0 0 1-6 0V6a3 3 0 0 1 3-3ZM5.5 11a6.5 6.5 0 0 0 13 0M12 17.5V21M8.5 21h7"
    case bell = "M6 16V11a6 6 0 0 1 12 0v5l1.500 2h-15ZM10 21h4"
    case up = "m6 15 6-6 6 6"
    case down = "m6 9 6 6 6-6"
    case remove = "m6 6 12 12M18 6 6 18"
    case memory = "M3 7h18v9H3ZM6 16v3M10 16v3M14 16v3M18 16v3M7.5 10v3M12 10v3M16.5 10v3"
    case processor = "M6 6h12v12H6ZM10 10h4v4h-4ZM9 2v4M15 2v4M9 18v4M15 18v4M2 9h4M2 15h4M18 9h4M18 15h4"
    case storage = "M4 5h16l2 9v5H2v-5ZM2 14h20M17.5 16.7h.01"
    case back = "m14.5 5-7 7 7 7"
    case settings = "M10.36 4.89L10.54 2.21A9.9 9.9 0 0 1 13.46 2.21L13.64 4.89A7.3 7.3 0 0 1 15.87 5.81L17.89 4.04A9.9 9.9 0 0 1 19.96 6.11L18.19 8.13A7.3 7.3 0 0 1 19.11 10.36L21.79 10.54A9.9 9.9 0 0 1 21.79 13.46L19.11 13.64A7.3 7.3 0 0 1 18.19 15.87L19.96 17.89A9.9 9.9 0 0 1 17.89 19.96L15.87 18.19A7.3 7.3 0 0 1 13.64 19.11L13.46 21.79A9.9 9.9 0 0 1 10.54 21.79L10.36 19.11A7.3 7.3 0 0 1 8.13 18.19L6.11 19.96A9.9 9.9 0 0 1 4.04 17.89L5.81 15.87A7.3 7.3 0 0 1 4.89 13.64L2.21 13.46A9.9 9.9 0 0 1 2.21 10.54L4.89 10.36A7.3 7.3 0 0 1 5.81 8.13L4.04 6.11A9.9 9.9 0 0 1 6.11 4.04L8.13 5.81A7.3 7.3 0 0 1 10.36 4.89ZM15.1 12A3.1 3.1 0 1 1 8.9 12A3.1 3.1 0 1 1 15.1 12Z"
    case claude = "M4 18V13M9.300 18V6M14.600 18v-8M20 18V9M2 21h20"
    case prayer = "M4 21v-8a8 8 0 0 1 16 0v8M2 21h20M12 5V2M9.500 21v-4a2.500 2.500 0 0 1 5 0v4"
    case awake = "M4 9h13v6a5 5 0 0 1-5 5H9a5 5 0 0 1-5-5ZM17 11h2a2.500 2.500 0 0 1 0 5h-2M8 3v3M12.500 3v3"
    case profile = "M12 12a4 4 0 1 0 0-8 4 4 0 0 0 0 8ZM4 21a8 8 0 0 1 16 0"
    case eject = "m5 13 7-8 7 8ZM5 18h14"
    case minus = "M6 12h12"
    case plus = "M6 12h12M12 6v12"
    case area = "M3 8V5a2 2 0 0 1 2-2h3M16 3h3a2 2 0 0 1 2 2v3M21 16v3a2 2 0 0 1-2 2h-3M8 21H5a2 2 0 0 1-2-2v-3M12 9v6M9 12h6"
    case screen = "M2 4h20v13H2ZM8 21h8M12 17v4"
    case timer = "M12 8v5l3 2M12 21a8 8 0 1 0 0-16 8 8 0 0 0 0 16ZM9.500 2h5"
    case undo = "M8 5 4 9l4 4M4 9h10a6 6 0 0 1 0 12h-3"
    case redo = "m16 5 4 4-4 4M20 9H10a6 6 0 0 0 0 12h3"
    case folder = "M3 7V5h6l2 2h10v12H3Z"
    case hide = "M3 3l18 18M10 6.200A9.500 9.500 0 0 1 21.500 12a15 15 0 0 1-2.400 3.200M6 7.500A14 14 0 0 0 2.500 12 9.800 9.800 0 0 0 15.800 17.700"
    case arrow = "M5 19 19 5M9 5h10v10"
    case box = "M4 6h16v12H4Z"
    case step = "M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18ZM10.500 9.500 12.500 8v8"
    case label = "M5 7V5h14v2M12 5v14M9.500 19h5"
    case window = "M3 5h18v14H3ZM3 9h18"
}

extension View {
    /// The back arrow is drawn pointing left. Right to left languages go back the other way.
    func pointsBack(_ applies: Bool = true) -> some View { modifier(ArrowDirection(flips: applies ? .rightToLeft : nil)) }
    func pointsForward() -> some View { modifier(ArrowDirection(flips: .leftToRight)) }
}

private struct ArrowDirection: ViewModifier {
    let flips: LayoutDirection?
    @Environment(\.layoutDirection) private var direction
    func body(content: Content) -> some View { content.scaleEffect(x: direction == flips ? -1 : 1) }
}

struct LineIconView: View {
    let icon: LineIcon
    var size: CGFloat = 16

    private struct Drawing: Shape {
        let path: Path
        // Shapes mirror themselves in right to left languages. A battery or a Bluetooth sign must not.
        var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }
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
