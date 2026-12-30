import AppKit
import SwiftUI

/// The colour tokens in the design guidelines. Hues are for readings only, never for buttons or surfaces.
enum Token: CaseIterable, Sendable {
    case ink, onInk, dim, line, glass, solid, fill, fillStrong, lift, edge
    case green, coral, blue, teal, gold, plum, red

    private var values: (light: (UInt32, Double), dark: (UInt32, Double)) {
        switch self {
        case .ink: ((0x14161A, 1), (0xF4F5F7, 1))
        case .onInk: ((0xFFFFFF, 1), (0x14161A, 1))
        case .dim: ((0x4B515B, 1), (0xB3B9C4, 1))
        case .line: ((0x141820, 0.13), (0xFFFFFF, 0.14))
        case .glass: ((0xFAFAFB, 0.74), (0x1B1D22, 0.74))
        case .solid: ((0xF6F6F7, 1), (0x1F2126, 1))
        case .fill: ((0x141820, 0.07), (0xFFFFFF, 0.08))
        case .fillStrong: ((0x141820, 0.13), (0xFFFFFF, 0.17))
        case .lift: ((0xFFFFFF, 0.62), (0xFFFFFF, 0.07))
        case .edge: ((0xFFFFFF, 0.85), (0xFFFFFF, 0.20))
        case .green: ((0x22B84A, 1), (0x32FF63, 1))
        case .coral: ((0xF0643A, 1), (0xFF8A62, 1))
        case .blue: ((0x0A84FF, 1), (0x2E9BFF, 1))
        case .teal: ((0x1596B8, 1), (0x5EE0E0, 1))
        case .gold: ((0xF07B0A, 1), (0xFFB340, 1))
        case .plum: ((0x9B3FE0, 1), (0xCC88FF, 1))
        case .red: ((0xE0342B, 1), (0xFF6B62, 1))
        }
    }

    func cgColor(dark: Bool) -> CGColor {
        let (hex, alpha) = dark ? values.dark : values.light
        return CGColor.hex(hex, alpha: alpha)
    }

    var nsColor: NSColor {
        NSColor(name: nil) { appearance in
            NSColor(cgColor: self.cgColor(dark: appearance.isDark)) ?? .labelColor
        }
    }

    var color: Color { Color(nsColor: nsColor) }

    /// The same hue for words and numbers. On light the bright one is too pale to read.
    var textColor: Color {
        let light: UInt32? = switch self {
        case .green: 0x177A37
        case .coral: 0xB8451F
        case .blue: 0x0A63C9
        case .teal: 0x0C6F8A
        case .gold: 0x9A5A00
        case .plum: 0x8330C4
        case .red: 0xC02A22
        default: nil
        }
        guard let light else { return color }
        return Color(nsColor: NSColor(name: nil) { appearance in
            NSColor(cgColor: appearance.isDark ? (self == .blue ? .hex(0x5FB2FF) : self.cgColor(dark: true)) : .hex(light)) ?? .labelColor
        })
    }

    /// Behind a white icon: the deeper light shade in both appearances, because white fades on the bright ones.
    var badgeColor: Color { Color(cgColor: cgColor(dark: false)) }
}

extension ShapeStyle where Self == Color {
    static func token(_ token: Token) -> Color { token.color }
}

extension CGColor {
    static func hex(_ value: UInt32, alpha: Double = 1) -> CGColor {
        CGColor(srgbRed: CGFloat(value >> 16 & 0xFF) / 255, green: CGFloat(value >> 8 & 0xFF) / 255,
                blue: CGFloat(value & 0xFF) / 255, alpha: alpha)
    }
}

extension NSAppearance {
    var isDark: Bool { bestMatch(from: [.aqua, .darkAqua, .vibrantLight, .vibrantDark]).map { $0 == .darkAqua || $0 == .vibrantDark } ?? false }
}

/// The type roles in the design guidelines. SwiftUI has no 650 weight, so those are semibold.
extension View {
    /// Arabic letters are joined, so any spacing breaks the words.
    func latinTracking(_ value: CGFloat) -> some View { tracking(Language.current.isRightToLeft ? 0 : value) }

    func hugeNumber() -> some View { font(.system(size: 40, weight: .semibold)).latinTracking(-1.4).monospacedDigit() }
    func cardNumber() -> some View { font(.system(size: 27, weight: .semibold)).latinTracking(-0.68).monospacedDigit() }
    func smallStat() -> some View { font(.system(size: 16, weight: .semibold)).monospacedDigit() }
    func titleText() -> some View { font(.system(size: 15, weight: .semibold)).latinTracking(-0.15) }
    func bodyText(_ weight: Font.Weight = .regular) -> some View { font(.system(size: 13, weight: weight)).monospacedDigit() }
    func captionText() -> some View { font(.system(size: 12)).monospacedDigit().foregroundStyle(.token(.dim)) }
}
