import Foundation
import IOKit.ps
import Testing
@testable import Brewbar

@MainActor
struct ReadingTests {
    init() { Language.current = .english }

    private func source(_ extra: [String: Any]) -> [String: Any] {
        [kIOPSTypeKey: kIOPSInternalBatteryType, kIOPSCurrentCapacityKey: 82, kIOPSMaxCapacityKey: 100]
            .merging(extra) { $1 }
    }

    @Test func batteryInUse() throws {
        let info = try #require(BatteryInfo.parse(
            source: source([kIOPSPowerSourceStateKey: kIOPSBatteryPowerValue, kIOPSTimeToEmptyKey: 312]),
            registry: ["Voltage": 12000, "Amperage": NSNumber(value: UInt64(bitPattern: -783)), "CycleCount": 187]))
        #expect(info.headline == "5h 12m left")
        #expect(info.detail == "Using 9.4 W")
        #expect(info.cycles == 187)
    }

    @Test func batteryOnPower() throws {
        let charging = try #require(BatteryInfo.parse(
            source: source([kIOPSPowerSourceStateKey: kIOPSACPowerValue, kIOPSIsChargingKey: true, kIOPSTimeToFullChargeKey: 40]),
            registry: [:]))
        #expect(charging.headline == "40m to full")
        let held = try #require(BatteryInfo.parse(
            source: source([kIOPSPowerSourceStateKey: kIOPSACPowerValue, kIOPSIsChargingKey: false]), registry: [:]))
        #expect(held.headline == "Plugged in, not charging")
        #expect(held.detail == "On power adapter")
    }

    @Test func unknownTimeIsNotInvented() throws {
        let info = try #require(BatteryInfo.parse(
            source: source([kIOPSPowerSourceStateKey: kIOPSBatteryPowerValue, kIOPSTimeToEmptyKey: -1]), registry: [:]))
        #expect(info.minutes == nil)
        #expect(info.headline == "Working out time left")
    }

    @Test func aPlainPowerSupplyIsNotABattery() {
        #expect(BatteryInfo.parse(source: [kIOPSTypeKey: kIOPSUPSType], registry: [:]) == nil)
    }

    @Test func batteryHealthReadsMacOSFigures() {
        let json = #"{"SPPowerDataType":[{"sppower_battery_health_info":{"sppower_battery_health":"Good","sppower_battery_health_maximum_capacity":"85%"}}]}"#
        #expect(BatteryHealth.parse(Data(json.utf8)) == BatteryHealth(maximumCapacity: "85%", condition: "Normal"))
        #expect(BatteryHealth.parse(Data("no".utf8)) == nil)
    }

    @Test func processorNeedsTwoLooks() {
        typealias Ticks = ProcessorSampler.Ticks
        #expect(ProcessorSampler.percent(from: Ticks(busy: 100, idle: 100), to: Ticks(busy: 125, idle: 175)) == 25)
        #expect(ProcessorSampler.percent(from: Ticks(busy: 1, idle: 1), to: Ticks(busy: 1, idle: 1)) == nil)
        #expect(ProcessorSampler.percent(from: Ticks(busy: 9, idle: 9), to: Ticks(busy: 1, idle: 1)) == nil)
    }

    @Test func liveReadingsAreSane() throws {
        let memory = try #require(MemoryInfo.read())
        #expect((1...100).contains(memory.percent))
        #expect(memory.used + memory.cached <= memory.total + memory.total / 10)
        let disk = try #require(VolumeInfo.readAll().first)
        #expect(disk.free > 0 && disk.free < disk.total)
    }

    @Test func aMacWithoutABatteryUsesOtherReadings() {
        let store = ReadingStore()
        store.hasBattery = false
        #expect(store.slots(for: IconStyle()) == [.memory, .storage, .processor])
        #expect(!store.available.contains(.battery))
        var style = IconStyle()
        style.slots = [.battery, .memory, .processor]
        #expect(!store.slots(for: style).contains(.battery))
    }

    @Test func missingValuesShowADash() {
        let reading = ReadingStore().reading(.memory)
        #expect(reading.valueText == "–" && reading.percent == nil && reading.fraction == 0)
        #expect(reading.spokenText == "Memory not available")
    }

    @Test func numbersReadLikeTheDesign() {
        #expect(Format.disk(158_000_000_000) == "158 GB")
        #expect(Format.disk(1_200_000_000_000) == "1.2 TB")
        #expect(Format.memory(6_227_702_579) == "5.8 GB")
        #expect(Format.uptime(6 * 86400 + 4 * 3600 + 60) == "6d 4h")
        #expect(Format.duration(minutes: 40) == "40m")
    }

    @Test func iconChoicesSurviveARestart() throws {
        let name = "BrewbarTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let first = SettingsStore(defaults: defaults)
        first.icon.shape = .buddy
        first.icon.slots = [.memory, .storage, .battery]
        #expect(SettingsStore(defaults: defaults).icon == first.icon)
    }
}
