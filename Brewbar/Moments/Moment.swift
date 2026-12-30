import Foundation

/// Something worth three seconds in the menu bar.
struct Moment: Equatable, Sendable {
    enum Kind: String, CaseIterable, Codable, Sendable {
        case prayer, claude, power, battery, microphone, accessory, heat, connection, volume, storage
        /// Brewbar's own messages while capturing. Always shown.
        case capture

        /// The ones people can turn off.
        static let choosable = allCases.filter { $0 != .capture }

        /// Follows what the user does, so a new one replaces the last at once.
        var isImmediate: Bool { self == .volume || self == .capture }

        var title: String {
            switch self {
            case .prayer: L("Prayer time is near")
            case .claude: L("Claude session almost used")
            case .power: L("Power connected")
            case .battery: L("Battery at 20% and 10%")
            case .microphone: L("Microphone in use")
            case .accessory: L("Accessory connects or runs low")
            case .heat: L("Mac runs hot")
            case .connection: L("Network drops or returns")
            case .volume: L("Volume changes")
            case .storage: L("Storage nearly full")
            case .capture: L("Capture")
            }
        }
    }

    var kind: Kind
    var icon: LineIcon
    var tint: Token
    var text: String
}

/// The few facts moments depend on. Nil means not known yet, and never causes a moment.
struct MomentFacts: Equatable, Sendable {
    struct Claude: Equatable, Sendable {
        var percent: Double
        var isNearLimit: Bool
    }

    var prayer: PrayerInfo.Cue?
    var claude: Claude?
    var battery: BatteryInfo?
    var devices: [BluetoothInfo.Device]?
    var isOnline: Bool?
    var sound: SoundInfo?
    var isHot: Bool?
    var isStorageFull: Bool?

    /// What is worth saying about the step from `old` to these facts.
    func moments(since old: MomentFacts) -> [Moment] {
        var result: [Moment] = []
        if let prayer, prayer.prayer != old.prayer?.prayer || prayer.isNow != old.prayer?.isNow {
            result.append(Moment(kind: .prayer, icon: .prayer, tint: .teal, text: prayer.text))
        }
        if let claude, claude.isNearLimit, old.claude?.isNearLimit == false {
            result.append(Moment(kind: .claude, icon: .claude, tint: .coral, text: L("Claude %@ used", Format.percent(claude.percent))))
        }
        if let before = old.battery, let now = battery {
            let percent = Format.percent(now.percent)
            if before.power == .battery, now.power != .battery {
                result.append(Moment(kind: .power, icon: .battery, tint: .green,
                                     text: now.power == .charging ? L("Charging, %@", percent) : L("Power connected, %@", percent)))
            }
            if now.power == .battery, [20.0, 10].contains(where: { before.percent > $0 && now.percent <= $0 }) {
                result.append(Moment(kind: .battery, icon: .battery, tint: .red, text: L("Battery %@", percent)))
            }
        }
        if let before = old.devices, let now = devices {
            for device in now {
                let previous = before.first { $0.name == device.name }
                let text = [device.name, device.battery.map { Format.percent(Double($0)) }].compactMap { $0 }.joined(separator: " · ")
                if previous == nil || (device.isLow && previous?.isLow == false) {
                    result.append(Moment(kind: .accessory, icon: .bluetooth, tint: device.isLow ? .red : .blue, text: text))
                }
            }
        }
        if let before = old.isOnline, let now = isOnline, before != now {
            result.append(Moment(kind: .connection, icon: .network, tint: now ? .teal : .red,
                                 text: now ? L("Back online") : L("No connection")))
        }
        if let before = old.sound, let now = sound {
            if !before.isMicrophoneInUse, now.isMicrophoneInUse {
                result.append(Moment(kind: .microphone, icon: .microphone, tint: .gold, text: L("Microphone in use")))
            }
            // Another output has another volume. That is not a volume change.
            if before.output == now.output, before.valueText != now.valueText {
                result.append(Moment(kind: .volume, icon: .sound, tint: .plum, text: "\(L("Volume")) · \(now.valueText)"))
            }
        }
        if old.isHot == false, isHot == true {
            result.append(Moment(kind: .heat, icon: .processor, tint: .red, text: L("Mac is running hot")))
        }
        if old.isStorageFull == false, isStorageFull == true {
            result.append(Moment(kind: .storage, icon: .storage, tint: .gold, text: L("Storage nearly full")))
        }
        return result
    }
}

/// One moment at a time. The same kind stays quiet for a minute, except volume, which follows the keys.
struct MomentQueue {
    static let seconds: TimeInterval = 3.2
    static let quiet: TimeInterval = 60

    private(set) var current: Moment?
    private var waiting: [Moment] = []
    private var lastShown: [Moment.Kind: Date] = [:]

    /// Returns true when what is on screen changed, so its time starts again.
    mutating func add(_ moment: Moment, at now: Date = Date()) -> Bool {
        if moment.kind.isImmediate, current?.kind == moment.kind || moment.kind == .capture {
            current = moment
            return true
        }
        if !moment.kind.isImmediate, let last = lastShown[moment.kind], now.timeIntervalSince(last) < Self.quiet { return false }
        lastShown[moment.kind] = now
        guard current == nil else {
            waiting.append(moment)
            return false
        }
        current = moment
        return true
    }

    /// Moves on to the next one, if any.
    mutating func advance() { current = waiting.isEmpty ? nil : waiting.removeFirst() }

    mutating func clear() {
        current = nil
        waiting = []
    }
}
