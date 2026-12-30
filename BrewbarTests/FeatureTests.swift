import Carbon.HIToolbox
import Foundation
import Testing
@testable import Brewbar

@MainActor
struct PrayerTests {
    init() { Language.current = .english }

    /// From api.aladhan.com for these coordinates, read on 2026-12-31. The Dhuhr to Isha of Makkah on 20 February are in Ramadan.
    nonisolated static let tables: [(city: String, date: String, times: String)] = [
        ("Cairo", "2027-01-15", "05:21 06:52 12:04 14:57 17:17 18:39"), ("Cairo", "2027-02-20", "05:04 06:31 12:09 15:21 17:47 19:05"),
        ("Cairo", "2027-03-21", "04:31 05:58 12:02 15:29 18:07 19:24"), ("Cairo", "2027-06-21", "04:08 05:54 12:57 16:32 19:59 21:33"),
        ("Cairo", "2027-09-23", "05:17 06:44 12:48 16:15 18:51 20:08"), ("Cairo", "2027-12-22", "05:14 06:47 11:53 14:41 17:00 18:23"),
        ("Makkah", "2027-01-15", "05:41 07:01 12:30 15:37 17:59 19:29"), ("Makkah", "2027-02-20", "05:32 06:48 12:34 15:52 18:21 20:21"),
        ("Makkah", "2027-06-21", "04:11 05:39 12:22 15:42 19:06 20:36"), ("Makkah", "2027-09-23", "04:53 06:10 12:13 15:39 18:16 19:46"),
        ("Dubai", "2027-01-15", "05:45 07:06 12:31 15:29 17:53 19:12"), ("Dubai", "2027-03-21", "05:05 06:22 12:29 15:52 18:33 19:47"),
        ("Dubai", "2027-06-21", "03:59 05:29 12:24 15:43 19:15 20:43"), ("Dubai", "2027-12-22", "05:37 07:00 12:20 15:15 17:37 18:57"),
    ]

    @Test(arguments: tables) func matchesPublishedTimes(city: String, date: String, times: String) throws {
        let place = PrayerCity.named(city)
        #expect(place.id == city)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = place.timeZone
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        let noon = try #require(formatter.date(from: "\(date) 12:00")), day = PrayerEngine.day(containing: noon, city: place, method: place.method)
        for (prayer, time) in zip(Prayer.allCases, times.split(separator: " ")) {
            let expected = try #require(formatter.date(from: "\(date) \(time)"))
            #expect(abs(day[prayer].timeIntervalSince(expected)) <= 60, "\(prayer) \(formatter.string(from: day[prayer])) instead of \(time)")
        }
    }

    private func info(_ hour: Int, _ minute: Int, _ choices: PrayerChoices = PrayerChoices(city: "Cairo")) -> PrayerInfo {
        PrayerInfo(choices: choices, now: Self.date(hour, minute))
    }

    private static func date(_ hour: Int, _ minute: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Africa/Cairo")!
        return calendar.date(from: DateComponents(year: 2027, month: 1, day: 15, hour: hour, minute: minute))!
    }

    @Test func nextPrayerSkipsSunriseAndCrossesMidnight() {
        #expect(info(6, 0).next == .dhuhr)
        #expect(info(23, 0).next == .fajr && info(23, 0).nextTime > info(23, 0).now)
        #expect(info(1, 0).next == .fajr && info(1, 0).previousTime < info(1, 0).now)
        #expect((0...100).contains(info(23, 0).percent))
        let asr = info(12, 30).nextTime
        #expect(PrayerInfo(choices: PrayerChoices(city: "Cairo"), now: asr - 600).remaining == "10m")
    }

    @Test func speaksTenMinutesBeforeAndOnTime() {
        let asr = info(12, 30).nextTime, choices = PrayerChoices(city: "Cairo")
        #expect(PrayerInfo(choices: choices, now: asr - 660).cue == nil)
        #expect(PrayerInfo(choices: choices, now: asr - 600).cue?.isNow == false)
        #expect(PrayerInfo(choices: choices, now: asr).cue?.isNow == true && PrayerInfo(choices: choices, now: asr).cue?.prayer == .asr)
        #expect(PrayerInfo(choices: choices, now: asr + 60).cue == nil)
    }

    @Test func alertsFollowTheChoices() {
        var choices = PrayerChoices(city: "Cairo")
        #expect(PrayerAlerts.upcoming(choices, now: Self.date(13, 0)).isEmpty)
        choices.alerts = [.asr, .isha]
        choices.adjust = [.asr: 3]
        let alerts = PrayerAlerts.upcoming(choices, now: Self.date(13, 0))
        #expect(alerts.count == 8 && alerts[0].title == "Asr" && Set(alerts.map(\.id)).count == 8)
        #expect(alerts[0].date.timeIntervalSince(info(13, 0).nextTime) == 180)
        choices.remindsBefore = true
        #expect(PrayerAlerts.upcoming(choices, now: Self.date(13, 0)).count == 16)
    }

    @Test func hanafiAsrIsLaterAndTheFarNorthStillHasTimes() {
        var hanafi = PrayerChoices(city: "Cairo")
        hanafi.hanafi = true
        #expect(info(13, 0, hanafi).nextTime.timeIntervalSince(info(13, 0).nextTime) > 1800)
        let june = Date(timeIntervalSince1970: 1_813_500_000), oslo = PrayerCity(id: "x", arabic: "x", latitude: 59.9, longitude: 10.7, zone: "Europe/Oslo", method: .league)
        let day = PrayerEngine.day(containing: june, city: oslo, method: .league)
        #expect(zip(Prayer.allCases, Prayer.allCases.dropFirst()).allSatisfy { day[$0] < day[$1] })
    }

    @Test func everyCityIsSound() {
        #expect(Set(PrayerCity.all.map(\.id)).count == PrayerCity.all.count)
        for city in PrayerCity.all {
            #expect(TimeZone(identifier: city.zone) != nil, "\(city.id)")
            // Noon near 12 by the city's clock catches swapped or mistyped coordinates.
            let noon = PrayerEngine.day(containing: Date(timeIntervalSince1970: 1_800_000_000), city: city, method: city.method)[.dhuhr]
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = city.timeZone
            #expect((11...13).contains(calendar.component(.hour, from: noon)), "\(city.id)")
        }
    }
}

@MainActor
struct ClaudeTests {
    init() { Language.current = .english }

    /// Everything happens in a temporary folder. The real settings are never touched.
    private func makeLink(_ settings: String?) throws -> ClaudeLink {
        let root = FileManager.default.temporaryDirectory.appending(path: "Brewbar tests \(UUID().uuidString)")
        let claude = root.appending(path: ".claude")
        try FileManager.default.createDirectory(at: claude, withIntermediateDirectories: true)
        let file = claude.appending(path: "settings.json")
        try settings?.write(to: file, atomically: true, encoding: .utf8)
        return ClaudeLink(settingsFile: file, folder: root.appending(path: "Application Support/Brewbar"))
    }

    private func read(_ link: ClaudeLink) throws -> String { try String(contentsOf: link.settingsFile, encoding: .utf8) }

    private static let settings = """
    {
      "model": "opus",
      "hooks": {"x": [{"command": "echo \\"statusLine\\": {"}]},
      "statusLine": {
        "type": "command",
        "padding": 0,
        "command": "sed 's/.*\\"name\\":\\"\\\\([a-z]*\\\\)\\".*/mine \\\\1/'"
      },
      "permissions": { "allow": ["Bash(ls:*)"] }
    }
    """

    private func run(_ link: ClaudeLink, input: String) throws -> String {
        let process = Process(), stdin = Pipe(), stdout = Pipe()
        process.executableURL = URL(filePath: "/bin/sh")
        process.arguments = ["-c", link.command]
        process.standardInput = stdin
        process.standardOutput = stdout
        try process.run()
        stdin.fileHandleForWriting.write(Data(input.utf8))
        try stdin.fileHandleForWriting.close()
        let data = stdout.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        #expect(process.terminationStatus == 0)
        return String(decoding: data, as: UTF8.self)
    }

    @Test func connectsAndGivesEverythingBack() throws {
        let link = try makeLink(Self.settings)
        #expect(!link.isConnected)
        try link.connect()
        #expect(link.isConnected)
        // Only the command changed.
        let connected = try read(link)
        #expect(connected.contains("\"padding\": 0") && connected.contains("\"model\": \"opus\"") && connected.contains("Bash(ls:*)"))
        #expect(connected.components(separatedBy: "\n").count == Self.settings.components(separatedBy: "\n").count)
        // Twice is the same as once, and must not lose the original.
        try link.connect()

        let input = """
        {"name":"sonnet","rate_limits":{"five_hour":{"used_percentage":23.5,"resets_at":1738425600},
        "seven_day":{"used_percentage":41.2,"resets_at":1738857600}},"cwd":"/secret/place"}
        """
        #expect(try run(link, input: input.replacingOccurrences(of: "\n", with: "")) == "mine sonnet\n" || run(link, input: input.replacingOccurrences(of: "\n", with: "")) == "mine sonnet")
        let usage = try #require(link.readUsage())
        #expect(usage.session == .init(percent: 23.5, resetsAt: Date(timeIntervalSince1970: 1_738_425_600)))
        #expect(usage.week?.percent == 41.2 && abs(usage.savedAt.timeIntervalSinceNow) < 10)
        #expect(try !String(contentsOf: link.usageFile, encoding: .utf8).contains("secret"))

        // A session without limits keeps the last numbers.
        _ = try run(link, input: #"{"name":"opus"}"#)
        #expect(link.readUsage() == usage)

        try link.disconnect()
        #expect(try read(link) == Self.settings)
        #expect(!link.isConnected && link.readUsage() == nil)
    }

    @Test func worksWithoutAStatusLine() throws {
        for settings in ["{}", "{\n  \"model\": \"opus\"\n}\n", nil, ""] {
            let link = try makeLink(settings)
            try link.connect()
            #expect(link.isConnected)
            #expect(try run(link, input: #"{"rate_limits":{"five_hour":{"used_percentage":5,"resets_at":1738425600}}}"#).isEmpty)
            #expect(link.readUsage()?.session?.percent == 5 && link.readUsage()?.week == nil)
            try link.disconnect()
            let after = try JSONSerialization.jsonObject(with: Data(read(link).utf8)) as? NSDictionary
            #expect(after?["statusLine"] == nil && after?["model"] as? String == (settings?.contains("opus") == true ? "opus" : nil))
        }
    }

    @Test func leavesAloneWhatItDoesNotUnderstand() throws {
        let broken = try makeLink("{ // comments\n \"statusLine\": {} }")
        #expect(throws: ClaudeLink.Problem.unreadable) { try broken.connect() }
        #expect(try read(broken) == "{ // comments\n \"statusLine\": {} }")

        let link = try makeLink(Self.settings)
        try link.connect()
        try Self.settings.write(to: link.settingsFile, atomically: true, encoding: .utf8)
        #expect(!link.isConnected)
        #expect(throws: ClaudeLink.Problem.changedSince) { try link.disconnect() }
        #expect(try read(link) == Self.settings)
    }

    @Test func keepsLinksAndPermissions() throws {
        let link = try makeLink(nil), real = link.folder.deletingLastPathComponent().deletingLastPathComponent().appending(path: "dotfiles.json")
        try "{}".write(to: real, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: real.path(percentEncoded: false))
        try FileManager.default.createSymbolicLink(at: link.settingsFile, withDestinationURL: real)
        try link.connect()
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: link.settingsFile.path(percentEncoded: false)).hasSuffix("dotfiles.json"))
        #expect(try FileManager.default.attributesOfItem(atPath: real.path(percentEncoded: false))[.posixPermissions] as? Int == 0o600)
    }

    @Test func paceAndResets() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        func usage(_ percent: Double, hoursLeft: Double, age: TimeInterval = 0) -> ClaudeUsage {
            ClaudeUsage(session: .init(percent: percent, resetsAt: now + hoursLeft * 3600), week: nil, savedAt: now - age)
        }
        #expect(usage(40, hoursLeft: 2.5).pace(now: now) == .endsAt(percent: 80))
        #expect(usage(80, hoursLeft: 2.5).pace(now: now) == .runsOut(now + 2250))
        #expect(usage(5, hoursLeft: 4.8).pace(now: now) == nil)
        #expect(ClaudeUsage.percent(usage(80, hoursLeft: -0.1).session, now: now) == 0)
        #expect(usage(80, hoursLeft: 1).headline(usage(80, hoursLeft: 1).session!, now: now) == "Resets in 1h 0m" || usage(80, hoursLeft: 1).headline(usage(80, hoursLeft: 1).session!, now: now) == "Resets in 1h")
        #expect(usage(80, hoursLeft: 1, age: 7200).age(now: now) == "As of 2h ago" || usage(80, hoursLeft: 1, age: 7200).age(now: now) == "As of 2h 0m ago")
        #expect(ClaudeUsage.parse(Data("{}".utf8)) == nil)
    }

    @Test func tokensOfTheLastSevenDays() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let now = Date(timeIntervalSince1970: 1_800_000_000) // 2027-01-15
        let json = #"{"version":9,"dailyModelTokens":[{"date":"2027-01-15","tokensByModel":{"claude-opus-4-7":300,"claude-haiku-4-5-20261001":100}},{"date":"2027-01-09","tokensByModel":{"claude-opus-4-7":100}},{"date":"2027-01-08","tokensByModel":{"claude-opus-4-7":999}}]}"#
        let history = try #require(ClaudeHistory.parse(Data(json.utf8), now: now, calendar: calendar))
        #expect(history.days.map(\.tokens) == [100, 0, 0, 0, 0, 0, 400])
        #expect(history.models == [.init(name: "Opus 4.7", tokens: 400), .init(name: "Haiku 4.5", tokens: 100)])
        #expect(ClaudeHistory.parse(Data(#"{"dailyModelTokens":[]}"#.utf8), now: now) == nil)
    }
}

@MainActor
struct ChoiceTests {
    init() { Language.current = .english }

    private func makeSettings() throws -> SettingsStore {
        let name = "BrewbarTests.\(UUID().uuidString)", defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        return SettingsStore(defaults: defaults)
    }

    @Test func profilesRememberTheIcon() throws {
        let settings = try makeSettings()
        #expect(settings.profile.name == "Work" && settings.icon.slots == nil)
        settings.setSlots([.battery, .sound, .memory])
        settings.use(settings.choices.profiles[1])
        #expect(settings.icon.slots == [.battery, .wifi, .prayer])
        settings.use(settings.choices.profiles[0])
        #expect(settings.icon.slots == [.battery, .sound, .memory])
        settings.addProfile()
        settings.addProfile()
        #expect(settings.choices.profiles.suffix(2).map(\.name) == ["New profile", "New profile 2"])
        settings.remove(settings.profile)
        #expect(settings.profile.name == "Work")
        for profile in settings.choices.profiles { settings.remove(profile) }
        #expect(settings.choices.profiles.count == 1)
    }

    @Test func olderChoicesStillOpen() throws {
        let choices = try JSONDecoder().decode(Choices.self, from: Data(#"{"usesGlass":false,"unfold":["battery"],"silenced":["nonsense"]}"#.utf8))
        #expect(!choices.usesGlass && choices.unfold == [.battery] && choices.silenced.isEmpty && choices.claudeLimit == 80)
        #expect(try JSONDecoder().decode(Choices.self, from: JSONEncoder().encode(choices)) == choices)
    }

    @Test func shortcutsInWords() {
        #expect(ShortcutAction.open.standard.title == "⌥Space")
        #expect(ShortcutAction.area.standard.title == "⌃⇧4")
        #expect(KeyCombo(key: kVK_F5, modifiers: cmdKey).title == "⌘F5")
    }

    @Test func caffeineStartsAndStops() {
        let caffeine = Caffeine()
        #expect(caffeine.start(for: 1800) && caffeine.valueText(now: Date()) == "30m")
        #expect(caffeine.start(for: nil) && caffeine.state == .untilStopped)
        caffeine.stop()
        #expect(!caffeine.isOn)
    }

    @Test func speedTestReport() {
        #expect(SpeedTest.parse(Data(#"{"base_rtt":50.7,"dl_throughput":27669494,"ul_throughput":9000000}"#.utf8)) == SpeedTest(down: 27.669494, up: 9, delay: 50.7))
        #expect(SpeedTest.parse(Data(#"{"error":1}"#.utf8)) == nil)
    }
}
