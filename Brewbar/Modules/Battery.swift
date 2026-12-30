import Foundation
import IOKit
import IOKit.ps

struct BatteryInfo: Equatable, Sendable {
    enum Power: Equatable, Sendable { case battery, charging, full, pluggedIn }

    var percent: Double
    var power: Power
    /// Minutes to empty or to full. Nil while macOS is still working it out.
    var minutes: Int?
    /// Power flowing out of or into the battery.
    var watts: Double?
    var cycles: Int?
    var designCycles: Int?

    var headline: String {
        switch power {
        case .battery: minutes.map { "\(Format.duration(minutes: $0)) left" } ?? "Working out time left"
        case .charging: minutes.map { "\(Format.duration(minutes: $0)) to full" } ?? "Charging"
        case .full: "Fully charged"
        case .pluggedIn: "Plugged in, not charging"
        }
    }

    var detail: String {
        guard let watts, watts >= 0.1 else { return power == .battery ? "On battery" : "On power adapter" }
        return String(format: power == .battery ? "Using %.1f W" : "Charging at %.1f W", watts)
    }

    /// Builds the reading from what IOKit reports. Nil means this Mac has no battery.
    static func parse(source: [String: Any], registry: [String: Any]) -> BatteryInfo? {
        guard source[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
              let current = source[kIOPSCurrentCapacityKey] as? Int,
              let maximum = source[kIOPSMaxCapacityKey] as? Int, maximum > 0 else { return nil }
        let percent = min(100, Double(current) / Double(maximum) * 100)
        let isPlugged = source[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
        let power: Power = if !isPlugged { .battery }
            else if source[kIOPSIsChargedKey] as? Bool == true { .full }
            else if source[kIOPSIsChargingKey] as? Bool == true { .charging }
            else { .pluggedIn }

        let rawMinutes: Int? = switch power {
        case .battery: source[kIOPSTimeToEmptyKey] as? Int
        case .charging: source[kIOPSTimeToFullChargeKey] as? Int
        case .full, .pluggedIn: nil
        }
        var watts: Double?
        if let volts = registry["Voltage"] as? NSNumber, let amps = registry["Amperage"] as? NSNumber {
            // Amperage is signed, but the registry may hand it over as unsigned.
            watts = abs(Double(amps.int64Value)) * volts.doubleValue / 1_000_000
        }
        return BatteryInfo(
            percent: percent, power: power,
            minutes: rawMinutes.flatMap { $0 > 0 ? $0 : nil }, watts: watts,
            cycles: registry["CycleCount"] as? Int, designCycles: registry["DesignCycleCount9C"] as? Int)
    }

    static func read() -> BatteryInfo? {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        let sources = list.compactMap {
            IOPSGetPowerSourceDescription(blob, $0)?.takeUnretainedValue() as? [String: Any]
        }
        return sources.lazy.compactMap { parse(source: $0, registry: registry()) }.first
    }

    private static func registry() -> [String: Any] {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return [:] }
        defer { IOObjectRelease(service) }
        var result: [String: Any] = [:]
        for key in ["Voltage", "Amperage", "CycleCount", "DesignCycleCount9C"] {
            result[key] = IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue()
        }
        return result
    }
}

/// Capacity and condition as System Settings shows them. macOS smooths the raw figures, so ask it for its own.
struct BatteryHealth: Equatable, Sendable {
    var maximumCapacity: String?
    var condition: String?

    static func parse(_ data: Data) -> BatteryHealth? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = root["SPPowerDataType"] as? [[String: Any]],
              let health = items.lazy.compactMap({ $0["sppower_battery_health_info"] as? [String: Any] }).first
        else { return nil }
        let condition = health["sppower_battery_health"] as? String
        return BatteryHealth(
            maximumCapacity: health["sppower_battery_health_maximum_capacity"] as? String,
            condition: condition == "Good" ? "Normal" : condition)
    }

    static func read() async -> BatteryHealth? {
        await Task.detached(priority: .utility) {
            let process = Process()
            process.executableURL = URL(filePath: "/usr/sbin/system_profiler")
            process.arguments = ["SPPowerDataType", "-json"]
            let output = Pipe()
            process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            guard (try? process.run()) != nil else { return nil }
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return parse(data)
        }.value
    }
}
