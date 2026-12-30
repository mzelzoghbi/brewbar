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
    var disk: DiskActivity?
    var prayer: PrayerInfo?
    let claude: ClaudeStatus
    let caffeine = Caffeine()
    let speedTester = SpeedTester()
    /// Rounded to the minute. Things that count down read this, so they move without their own timers.
    var minute = Date()
    /// Whether this Mac has a battery. Nil until the first check.
    var hasBattery: Bool?

    private(set) var processorHistory: [Double] = []
    private(set) var networkHistory: [Double] = []

    init(claude: ClaudeStatus = ClaudeStatus()) {
        self.claude = claude
    }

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
        ReadingID.allCases.filter {
            switch $0 {
            case .battery: hasBattery != false
            case .wifi: hasWifi != false
            case .claude: claude.isInstalled
            default: true
            }
        }
    }

    func reading(_ id: ReadingID) -> Reading {
        switch id {
        case .battery:
            guard let battery else { break }
            return Reading(id: id, percent: battery.percent, valueText: Format.percent(battery.percent), note: battery.headline)
        case .claude:
            guard claude.isConnected else { return Reading(id: id, percent: nil, valueText: L("Connect"), note: L("Not connected")) }
            guard let usage = claude.usage else { return Reading(id: id, percent: nil, valueText: "–", note: L("Waiting for Claude Code")) }
            guard let window = usage.session ?? usage.week, let percent = ClaudeUsage.percent(window, now: minute) else { break }
            return Reading(id: id, percent: percent, valueText: Format.percent(percent), note: usage.headline(window, now: minute))
        case .prayer:
            guard let prayer else { break }
            return Reading(id: id, percent: prayer.percent, valueText: "\(prayer.next.title) \(prayer.remaining)",
                           note: "\(prayer.clock(prayer.nextTime)) · \(prayer.city.title)")
        case .awake:
            return Reading(id: id, percent: caffeine.isOn ? 100 : 0, valueText: caffeine.valueText(now: minute))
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
            : [.battery, claude.isConnected ? .claude : .processor, .memory]
        guard let chosen = style.slots, chosen.count == 3 else { return defaults }
        return zip(chosen, defaults).map { available.contains($0) ? $0 : $1 }
    }

    func facts(claudeLimit: Double) -> MomentFacts {
        let claudePercent = ClaudeUsage.percent(claude.usage?.session, now: minute)
        return MomentFacts(prayer: prayer?.cue, claude: claudePercent.map { .init(percent: $0, isNearLimit: $0 >= claudeLimit) },
                    battery: battery, devices: bluetooth?.devices, isOnline: connection?.isOnline, sound: sound,
                    isHot: processor.map { $0.heat == .hot }, isStorageFull: volumes.first.map { $0.usedPercent >= 95 })
    }
}
