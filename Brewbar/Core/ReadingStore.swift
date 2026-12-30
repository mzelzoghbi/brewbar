import Foundation
import Observation

/// The single source of live values. The icon, the home panel and every page read from here.
@MainActor @Observable
final class ReadingStore {
    var battery: BatteryInfo?
    var batteryHealth: BatteryHealth?
    var wifi: WifiInfo?
    /// Whether this Mac has Wi-Fi. Nil until the first check.
    var hasWifi: Bool?
    var bluetooth: BluetoothInfo?
    var sound: SoundInfo?
    var network: NetworkInfo?
    var connection: Connection?
    var memory: MemoryInfo?
    var processor: ProcessorInfo?
    var volumes: [VolumeInfo] = []
    /// Whether this Mac has a battery. Nil until the first check.
    var hasBattery: Bool?

    private(set) var processorHistory: [Double] = []
    private(set) var networkHistory: [Double] = []

    func addProcessor(_ info: ProcessorInfo) {
        processor = info
        Self.append(info.percent, to: &processorHistory)
    }

    func addNetwork(_ info: NetworkInfo) {
        network = info
        Self.append(info.down, to: &networkHistory)
    }

    private static func append(_ value: Double, to history: inout [Double]) {
        history.append(value)
        history.removeFirst(max(0, history.count - 40))
    }

    /// Readings that exist on this Mac, in home panel order.
    var available: [ReadingID] {
        ReadingID.allCases.filter { ($0 != .battery || hasBattery != false) && ($0 != .wifi || hasWifi != false) }
    }

    func reading(_ id: ReadingID) -> Reading {
        switch id {
        case .battery:
            guard let battery else { break }
            return Reading(id: id, percent: battery.percent, valueText: Format.percent(battery.percent), note: battery.headline)
        case .wifi:
            guard let wifi else { break }
            let note = wifi.isOn ? wifi.headline : ""
            return Reading(id: id, percent: wifi.percent, valueText: wifi.valueText, note: note)
        case .bluetooth:
            guard let bluetooth else { break }
            let names = bluetooth.devices.map(\.name).joined(separator: Language.current.isRightToLeft ? "، " : ", ")
            // The device closest to empty is the one worth watching.
            let percent = bluetooth.devices.compactMap(\.battery).min().map(Double.init)
            return Reading(id: id, percent: bluetooth.isOn ? percent : 0, valueText: bluetooth.isOn ? L("On") : L("Off"),
                           note: bluetooth.isOn && names.isEmpty ? L("No devices connected") : names)
        case .sound:
            guard let sound else { break }
            return Reading(id: id, percent: sound.percent, valueText: sound.valueText, note: sound.output?.name ?? "")
        case .network:
            guard let network else { break }
            return Reading(id: id, percent: network.percent, valueText: Format.rate(network.down),
                           note: L("%@ up", Format.rate(network.up)))
        case .memory:
            guard let memory else { break }
            return Reading(id: id, percent: memory.percent, valueText: Format.percent(memory.percent),
                           note: L("%@ of %@", Format.memory(memory.used), Format.memory(memory.total, digits: 0)))
        case .processor:
            guard let processor else { break }
            return Reading(id: id, percent: processor.percent, valueText: Format.percent(processor.percent), note: processor.heat.title)
        case .storage:
            guard let main = volumes.first else { break }
            return Reading(id: id, percent: main.usedPercent, valueText: L("%@ free", Format.disk(main.free)),
                           note: L("of %@", Format.disk(main.total)))
        }
        return .unavailable(id)
    }

    /// The three readings on the icon. Without a battery, defaults move to what the Mac does have.
    func slots(for style: IconStyle) -> [ReadingID] {
        let defaults: [ReadingID] = hasBattery == false
            ? [.memory, .storage, .processor]
            : [.battery, .processor, .memory]
        guard let chosen = style.slots, chosen.count == 3 else { return defaults }
        return zip(chosen, defaults).map { available.contains($0) ? $0 : $1 }
    }

    var facts: MomentFacts {
        MomentFacts(battery: battery, devices: bluetooth?.devices, isOnline: connection?.isOnline, sound: sound,
                    isHot: processor.map { $0.heat == .hot }, isStorageFull: volumes.first.map { $0.usedPercent >= 95 })
    }
}
