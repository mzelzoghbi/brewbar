import Foundation
import Observation

enum IconShape: String, CaseIterable, Codable, Sendable {
    case slashes, arches, dial, halo, buddy

    var title: String { rawValue.capitalized }

    /// What each of the three readings is called in this shape.
    var slotNames: [String] {
        switch self {
        case .slashes: [L("Left"), L("Middle"), L("Right")]
        case .arches: [L("Outer arch"), L("Middle arch"), L("Inner arch")]
        case .dial: [L("Arc"), L("Needle"), L("Base line")]
        case .halo: [L("Ring"), L("Centre"), L("Dots")]
        case .buddy: [L("Body fill"), L("Smile"), L("Eyes")]
        }
    }
}

enum IconPalette: String, CaseIterable, Codable, Sendable {
    case automatic, mono, nile, dune, coral, fig, palm, dusk, ice

    /// The others are names, and names stay as they are.
    var title: String { self == .automatic ? L("Automatic") : rawValue.capitalized }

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
    var title: String {
        switch self {
        case .solid: L("Solid")
        case .gradient: L("Gradient")
        case .steps: L("Steps")
        }
    }
}

enum IconWeight: String, CaseIterable, Codable, Sendable {
    case thin, regular, bold
    var title: String {
        switch self {
        case .thin: L("Thin")
        case .regular: L("Regular")
        case .bold: L("Bold")
        }
    }
    var scale: CGFloat {
        switch self {
        case .thin: 2.7 / 3.4
        case .regular: 1
        case .bold: 3.9 / 3.4
        }
    }
}

struct IconStyle: Codable, Equatable, Sendable {
    /// How tall the icon can be, in points. The menu bar is 24 on most screens.
    static let sizes = 15.0...21.0

    var shape = IconShape.slashes
    /// Nil until the user picks, so better defaults can reach them later.
    var slots: [ReadingID]?
    var palette = IconPalette.automatic
    var finish = IconFinish.solid
    var weight = IconWeight.regular
    var points = 18.5
    var showsNumber = false

    /// Buddy is a filled shape, so steps mean nothing to it.
    var effectiveFinish: IconFinish { shape == .buddy && finish == .steps ? .solid : finish }
}

extension IconStyle {
    /// Anything missing or unknown falls back to its default, so an update never loses the rest.
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        func read<Value: Decodable>(_ key: CodingKeys, _ fallback: Value) -> Value {
            (try? box.decode(Value.self, forKey: key)) ?? fallback
        }
        shape = read(.shape, shape)
        slots = read(.slots, slots)
        palette = read(.palette, palette)
        finish = read(.finish, finish)
        weight = read(.weight, weight)
        points = min(max(read(.points, points), Self.sizes.lowerBound), Self.sizes.upperBound)
        showsNumber = read(.showsNumber, showsNumber)
    }
}

/// Everything the user can choose, saved as one piece.
struct Choices: Codable, Equatable, Sendable {
    var usesGlass = true
    /// Nil follows the Mac.
    var language: Language?
    /// What the icon unfolds into, left to right.
    var unfold: [ReadingID] = [.network, .sound, .wifi, .battery]
    var silenced: Set<Moment.Kind> = []
}

@MainActor @Observable
final class SettingsStore {
    static let unfoldLimit = 5

    var icon: IconStyle { didSet { if icon != oldValue { save(icon, Self.iconKey) } } }
    var choices: Choices {
        didSet {
            guard choices != oldValue else { return }
            // Before anything redraws, so new text is already in the new language.
            Language.current = language
            save(choices, Self.choicesKey)
        }
    }

    var language: Language { choices.language ?? .system }

    private static let iconKey = "iconStyle"
    private static let choicesKey = "choices"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        func load<Value: Decodable>(_ key: String) -> Value? {
            defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
        }
        self.defaults = defaults
        icon = load(Self.iconKey) ?? IconStyle()
        choices = load(Self.choicesKey) ?? Choices()
        Language.current = language
    }

    private func save(_ value: some Encodable, _ key: String) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }
}
