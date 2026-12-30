import Foundation

/// Everything Brewbar can measure. The order here is the order on the home panel.
enum ReadingID: String, CaseIterable, Codable, Identifiable, Sendable {
    case battery, processor, memory, storage

    var id: Self { self }

    var title: String {
        switch self {
        case .battery: "Battery"
        case .processor: "Processor"
        case .memory: "Memory"
        case .storage: "Storage"
        }
    }

    var tint: Token {
        switch self {
        case .battery: .green
        case .processor: .plum
        case .memory: .blue
        case .storage: .gold
        }
    }

    var icon: LineIcon {
        switch self {
        case .battery: .battery
        case .processor: .processor
        case .memory: .memory
        case .storage: .storage
        }
    }

    /// True when a high value is bad news. Buddy's mood depends on it.
    var isHighBad: Bool { self != .battery }
}

/// One measured value, ready to show. `percent` is nil when it could not be measured.
struct Reading: Equatable, Sendable {
    let id: ReadingID
    var percent: Double?
    var valueText: String

    static func unavailable(_ id: ReadingID) -> Reading {
        Reading(id: id, percent: nil, valueText: "–")
    }

    /// Between 0 and 1. A value that could not be measured draws as an empty track.
    var fraction: Double { min(max((percent ?? 0) / 100, 0), 1) }

    var spokenText: String {
        guard let percent else { return "\(id.title) not available" }
        return "\(id.title) \(Int(percent.rounded())) percent"
    }
}
