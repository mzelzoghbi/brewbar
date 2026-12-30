import Foundation

/// Everything Brewbar can measure. The order here is the order on the home panel.
enum ReadingID: String, CaseIterable, Codable, Identifiable, Sendable {
    case battery, claude, prayer, wifi, bluetooth, sound, network, memory, processor, storage, awake

    var id: Self { self }

    var title: String {
        switch self {
        case .battery: L("Battery")
        case .claude: "Claude"
        case .prayer: L("Prayer")
        case .awake: L("Caffeine")
        case .wifi: L("Wi-Fi")
        case .bluetooth: L("Bluetooth")
        case .sound: L("Sound")
        case .network: L("Network")
        case .memory: L("Memory")
        case .processor: L("Processor")
        case .storage: L("Storage")
        }
    }

    var tint: Token {
        switch self {
        case .battery: .green
        case .wifi, .bluetooth, .memory: .blue
        case .sound, .processor: .plum
        case .network, .prayer: .teal
        case .storage, .awake: .gold
        case .claude: .coral
        }
    }

    var icon: LineIcon {
        switch self {
        case .battery: .battery
        case .claude: .claude
        case .prayer: .prayer
        case .awake: .awake
        case .wifi: .wifi
        case .bluetooth: .bluetooth
        case .sound: .sound
        case .network: .network
        case .memory: .memory
        case .processor: .processor
        case .storage: .storage
        }
    }

    /// True when a high value is bad news. Buddy's mood depends on it.
    var isHighBad: Bool { [.claude, .network, .memory, .processor, .storage].contains(self) }
}

/// One measured value, ready to show. `percent` is nil when it could not be measured.
struct Reading: Equatable, Sendable {
    let id: ReadingID
    var percent: Double?
    var valueText: String
    /// The quieter second line on the home panel.
    var note = ""

    static func unavailable(_ id: ReadingID) -> Reading {
        Reading(id: id, percent: nil, valueText: "–")
    }

    /// Between 0 and 1. A value that could not be measured draws as an empty track.
    var fraction: Double { min(max((percent ?? 0) / 100, 0), 1) }

    var spokenText: String { valueText == "–" ? L("%@ not available", id.title) : "\(id.title) \(valueText)" }
}
