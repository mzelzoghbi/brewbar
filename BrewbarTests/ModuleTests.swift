import Foundation
import Testing
@testable import Brewbar

@MainActor
struct ModuleTests {
    init() { Language.current = .english }

    @Test func networkSpeedComesFromTwoLooks() {
        typealias Counter = NetworkSampler.Counter
        let old = ["en0": Counter(received: 1000, sent: 100), "en1": Counter(received: 900, sent: 900)]
        // en1 restarted and en5 is new. Neither may look like a burst.
        let new = ["en0": Counter(received: 5000, sent: 300), "en1": Counter(received: 10, sent: 10), "en5": Counter(received: 9_000_000, sent: 0)]
        #expect(NetworkSampler.rate(from: old, to: new, seconds: 2) == NetworkInfo(down: 2000, up: 100))
        #expect(NetworkSampler.rate(from: old, to: new, seconds: 0) == nil)
        #expect(Format.rate(1_400_000) == "1.4 MB/s")
        #expect(Format.rate(48_200) == "48 KB/s")
        #expect(Format.rate(999_900) == "1.0 MB/s")
    }

    @Test func bluetoothReport() throws {
        let json = #"""
        {"SPBluetoothDataType":[{"controller_properties":{"controller_state":"attrib_on"},
        "device_connected":[{"MX Master":{"device_batteryLevelMain":"18%"}},
        {"AirPods Pro":{"device_batteryLevelLeft":"70%","device_batteryLevelRight":"64%","device_batteryLevelCase":"5%"}},{"Old Keyboard":{}}],
        "device_not_connected":[{"Watch":{}}]}]}
        """#
        let info = try #require(BluetoothInfo.parse(Data(json.utf8)))
        #expect(info.isOn)
        #expect(info.devices == [.init(name: "AirPods Pro", battery: 64), .init(name: "MX Master", battery: 18), .init(name: "Old Keyboard", battery: nil)])
        #expect(info.devices.map(\.isLow) == [false, true, false])
        #expect(BluetoothInfo.parse(Data("no".utf8)) == nil)
    }

    @Test func wifiInWords() {
        var info = WifiInfo(isOn: true, name: nil, isConnected: true, signal: -52, channel: 44, speed: 866, address: "10.0.0.2")
        #expect(info.headline == "Connected" && info.valueText == "Strong" && info.percent == 96)
        #expect(info.detail == "10.0.0.2, channel 44, 866 Mbps")
        info.isConnected = false
        #expect(info.headline == "Not connected" && info.percent == 0)
        info.isOn = false
        #expect(info.valueText == "Off")
        #expect(NearbyNetwork.merge([.init(name: "A", signal: -80), .init(name: "B", signal: -60), .init(name: "A", signal: -50)])
            == [.init(name: "A", signal: -50), .init(name: "B", signal: -60)])
    }

    private func sound(_ volume: Double, output: UInt32 = 1, mic: Bool = false) -> SoundInfo {
        SoundInfo(volume: volume, isMuted: false, output: AudioDevice(id: output, name: "x"), input: nil,
                  outputs: [], inputs: [], isMicrophoneInUse: mic)
    }

    private func battery(_ percent: Double, _ power: BatteryInfo.Power) -> BatteryInfo { BatteryInfo(percent: percent, power: power) }

    @Test func momentsFollowChangesOnly() {
        var old = MomentFacts()
        var new = MomentFacts(battery: battery(82, .charging), devices: [.init(name: "AirPods Pro", battery: 64)], isOnline: true,
                              sound: sound(0.4, mic: true), isHot: true, isStorageFull: true)
        // The first look at the Mac is not news.
        #expect(new.moments(since: old).isEmpty)
        #expect(new.moments(since: new).isEmpty)

        old = MomentFacts(battery: battery(82, .battery), devices: [], isOnline: false, sound: sound(0.4), isHot: false, isStorageFull: false)
        #expect(new.moments(since: old).map(\.text) == ["Charging, 82%", "AirPods Pro · 64%", "Back online", "Microphone in use",
                                                       "Mac is running hot", "Storage nearly full"])
        old.battery = battery(21, .battery)
        new.battery = battery(20, .battery)
        #expect(new.moments(since: old).first?.text == "Battery 20%")
        old.battery = battery(20, .battery)
        new.battery = battery(19, .battery)
        #expect(new.moments(since: old).first?.kind != .battery)
    }

    @Test func prayerAndClaudeSpeakOnce() {
        let soon = PrayerInfo.Cue(prayer: .asr, isNow: false, text: "Asr in 10m"), now = PrayerInfo.Cue(prayer: .asr, isNow: true, text: "Asr · 2:57 PM")
        #expect(MomentFacts(prayer: soon).moments(since: MomentFacts()).map(\.text) == ["Asr in 10m"])
        var later = soon
        later.text = "Asr in 9m"
        #expect(MomentFacts(prayer: later).moments(since: MomentFacts(prayer: soon)).isEmpty)
        #expect(MomentFacts(prayer: now).moments(since: MomentFacts(prayer: soon)).map(\.text) == ["Asr · 2:57 PM"])
        let calm = MomentFacts(claude: .init(percent: 79, isNearLimit: false)), near = MomentFacts(claude: .init(percent: 81, isNearLimit: true))
        #expect(near.moments(since: calm).map(\.text) == ["Claude 81% used"])
        #expect(near.moments(since: near).isEmpty && near.moments(since: MomentFacts()).isEmpty)
    }

    @Test func anotherOutputIsNotAVolumeChange() {
        let old = MomentFacts(sound: sound(0.4))
        #expect(MomentFacts(sound: sound(0.5)).moments(since: old).map(\.text) == ["Volume · 50%"])
        #expect(MomentFacts(sound: sound(0.9, output: 2)).moments(since: old).isEmpty)
    }

    @Test func momentsTakeTurns() {
        func moment(_ kind: Moment.Kind, _ text: String = "") -> Moment { Moment(kind: kind, icon: .battery, tint: .green, text: text) }
        var queue = MomentQueue()
        let start = Date()
        let steps = [queue.add(moment(.power), at: start), queue.add(moment(.heat), at: start), queue.add(moment(.power), at: start + 30)]
        #expect(steps == [true, false, false])
        queue.advance()
        #expect(queue.current?.kind == .heat)
        queue.advance()
        #expect(queue.current == nil)
        let later = [queue.add(moment(.volume, "1"), at: start), queue.add(moment(.volume, "2"), at: start), queue.add(moment(.power), at: start + 61)]
        #expect(later == [true, true, false] && queue.current?.text == "2")
    }

    @Test func unfoldedReadingsFitTheirRoom() {
        let labels = [ReadingID.network, .sound, .battery].map { MenuBarDrawing.Label(id: $0, icon: $0.icon, tint: $0.tint, text: "82%") }
        let one = MenuBarDrawing.width(of: labels[0])
        #expect(StatusItemController.fitting(labels, room: 999).count == 3)
        // The ones nearest the icon stay.
        #expect(StatusItemController.fitting(labels, room: one * 2 + 1).map(\.id) == [.sound, .battery])
        #expect(StatusItemController.fitting(labels, room: 5).isEmpty)
        let readings = [ReadingID.battery, .processor, .memory].map { Reading(id: $0, percent: 50, valueText: "") }
        let bar = MenuBarDrawing(glyph: Glyph(style: IconStyle(), readings: readings, dark: false), glyphHeight: 18.5, unfolded: labels)
        #expect(bar.reading(at: 2)?.id == .network)
        #expect(bar.reading(at: one * 2 + 3)?.id == .battery)
        #expect(bar.reading(at: one * 3 + 3) == nil)
    }

    @Test func iconSizeIsTheVisibleHeight() {
        for shape in IconShape.allCases {
            var style = IconStyle()
            style.shape = shape
            let readings = [ReadingID.battery, .processor, .memory].map { Reading(id: $0, percent: 50, valueText: "") }
            let size = Glyph(style: style, readings: readings, dark: false).fitted(height: 18.5)
            #expect(size.height <= 18.51 && size.width <= 18.5 * 1.25 + 0.01)
            #expect(size.height > 18.4 || size.width > 23.1)
        }
    }

    @Test func olderIconChoicesStillLoad() throws {
        // Saved by build 2, which had three fixed sizes.
        let saved = #"{"shape":"halo","palette":"nile","finish":"solid","weight":"bold","size":"large","showsNumber":true,"slots":["memory","storage","battery"]}"#
        let style = try JSONDecoder().decode(IconStyle.self, from: Data(saved.utf8))
        #expect(style.shape == .halo && style.palette == .nile && style.weight == .bold && style.showsNumber)
        #expect(style.slots == [.memory, .storage, .battery] && style.points == 18.5)
    }

    @Test func everyLanguageIsComplete() throws {
        defer { Language.current = .english }
        func strings(_ language: Language) throws -> [String: String] {
            let url = try #require(Bundle.main.url(forResource: "Localizable", withExtension: "strings", subdirectory: nil, localization: language.rawValue))
            return try #require(NSDictionary(contentsOf: url) as? [String: String])
        }
        let english = try strings(.english)
        #expect(english.count > 100)
        for language in Language.allCases {
            let texts = try strings(language)
            #expect(Set(texts.keys) == Set(english.keys), "\(language)")
            for (key, text) in texts {
                #expect(!text.isEmpty && text.components(separatedBy: "%@").count == key.components(separatedBy: "%@").count, "\(language): \(key)")
            }
        }
        Language.current = .arabic
        #expect(ReadingID.battery.title == "البطارية")
        #expect(Format.disk(1_200_000_000_000) == "\u{2066}1.2 TB\u{2069}")
        Language.current = .german
        #expect(Format.disk(1_200_000_000_000) == "1,2 TB")
    }

    @Test func liveSystemAnswers() async throws {
        #expect(SoundSystem.read().outputs.allSatisfy { !$0.name.isEmpty })
        var sampler = NetworkSampler()
        #expect(sampler.read() == nil)
        try await Task.sleep(for: .milliseconds(200))
        #expect((sampler.read()?.down ?? -1) >= 0)
    }
}
