import Foundation
import Observation

enum IconShape: String, CaseIterable, Codable, Sendable {
    case slashes, arches, dial, halo, buddy

    var title: String { rawValue.capitalized }

    /// What each of the three readings is called in this shape.
    var slotNames: [String] {
        switch self {
        case .slashes: ["Left", "Middle", "Right"]
        case .arches: ["Outer arch", "Middle arch", "Inner arch"]
        case .dial: ["Arc", "Needle", "Base line"]
        case .halo: ["Ring", "Centre", "Dots"]
        case .buddy: ["Body fill", "Smile", "Eyes"]
        }
    }
}

enum IconPalette: String, CaseIterable, Codable, Sendable {
    case automatic, mono, nile, dune, coral, fig, palm, dusk, ice

    var title: String { rawValue.capitalized }

    /// Two theme colours, or nil for Automatic and Mono.
    var colors: (UInt32, UInt32)? {
        switch self {
        case .automatic, .mono: nil
        case .nile: (0x1488C9, 0x17B8A6)
        case .dune: (0xB9782C, 0xDBA24F)
        case .coral: (0xDC5A35, 0xF0876B)
        case .fig: (0x8040B5, 0xC06BD0)
        case .palm: (0x24914F, 0x7FBA3C)
        case .dusk: (0x3F57C7, 0xC4629B)
        case .ice: (0x4A90B8, 0x8FC3DD)
        }
    }
}

enum IconFinish: String, CaseIterable, Codable, Sendable {
    case solid, gradient, steps
    var title: String { rawValue.capitalized }
}

enum IconWeight: String, CaseIterable, Codable, Sendable {
    case thin, regular, bold
    var title: String { rawValue.capitalized }
    var scale: CGFloat {
        switch self {
        case .thin: 2.7 / 3.4
        case .regular: 1
        case .bold: 3.9 / 3.4
        }
    }
}

enum IconSize: String, CaseIterable, Codable, Sendable {
    case small, medium, large
    var title: String { String(rawValue.prefix(1)).uppercased() }
    var points: CGFloat {
        switch self {
        case .small: 17
        case .medium: 20
        case .large: 23
        }
    }
}

struct IconStyle: Codable, Equatable, Sendable {
    var shape = IconShape.slashes
    /// Nil until the user picks, so better defaults can reach them later.
    var slots: [ReadingID]?
    var palette = IconPalette.automatic
    var finish = IconFinish.solid
    var weight = IconWeight.regular
    var size = IconSize.medium
    var showsNumber = false

    /// Buddy is a filled shape, so steps mean nothing to it.
    var effectiveFinish: IconFinish { shape == .buddy && finish == .steps ? .solid : finish }
}

@MainActor @Observable
final class SettingsStore {
    var icon: IconStyle {
        didSet {
            guard icon != oldValue, let data = try? JSONEncoder().encode(icon) else { return }
            defaults.set(data, forKey: Self.iconKey)
        }
    }

    private static let iconKey = "iconStyle"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        icon = defaults.data(forKey: Self.iconKey)
            .flatMap { try? JSONDecoder().decode(IconStyle.self, from: $0) } ?? IconStyle()
    }
}
