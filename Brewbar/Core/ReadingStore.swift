import Foundation
import Observation

/// The single source of live values. The icon, the home panel and every page read from here.
@MainActor @Observable
final class ReadingStore {
    var battery: BatteryInfo?
    var batteryHealth: BatteryHealth?
    var memory: MemoryInfo?
    var processor: ProcessorInfo?
    var volumes: [VolumeInfo] = []
    /// Whether this Mac has a battery. Nil until the first check.
    var hasBattery: Bool?

    private(set) var processorHistory: [Double] = []

    func addProcessor(_ info: ProcessorInfo) {
        processor = info
        processorHistory.append(info.percent)
        processorHistory.removeFirst(max(0, processorHistory.count - 40))
    }

    /// Readings that exist on this Mac, in home panel order.
    var available: [ReadingID] {
        ReadingID.allCases.filter { $0 != .battery || hasBattery != false }
    }

    func reading(_ id: ReadingID) -> Reading {
        switch id {
        case .battery:
            guard let battery else { return .unavailable(id) }
            return Reading(id: id, percent: battery.percent, valueText: Format.percent(battery.percent))
        case .processor:
            guard let processor else { return .unavailable(id) }
            return Reading(id: id, percent: processor.percent, valueText: Format.percent(processor.percent))
        case .memory:
            guard let memory else { return .unavailable(id) }
            return Reading(id: id, percent: memory.percent, valueText: Format.percent(memory.percent))
        case .storage:
            guard let main = volumes.first else { return .unavailable(id) }
            return Reading(id: id, percent: main.usedPercent, valueText: "\(Format.disk(main.free)) free")
        }
    }

    /// The three readings on the icon. Without a battery, defaults move to what the Mac does have.
    func slots(for style: IconStyle) -> [ReadingID] {
        let defaults: [ReadingID] = hasBattery == false
            ? [.memory, .storage, .processor]
            : [.battery, .processor, .memory]
        guard let chosen = style.slots, chosen.count == 3 else { return defaults }
        return zip(chosen, defaults).map { available.contains($0) ? $0 : $1 }
    }
}
