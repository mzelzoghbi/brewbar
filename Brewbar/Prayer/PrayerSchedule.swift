import Foundation
import UserNotifications

struct PrayerChoices: Codable, Equatable, Sendable {
    /// Nil picks a city in the Mac's time zone.
    var city: String?
    /// Asr when a shadow is twice the object's length.
    var hanafi = false
    /// Minutes the user adds to a time, to match their mosque.
    var adjust: [Prayer: Int] = [:]
    /// Days the user adds to the Hijri date.
    var hijriOffset = 0
    var alerts: Set<Prayer> = []
    var remindsBefore = false
}

/// Today's times, and what comes next. Recalculated, never stored.
struct PrayerInfo: Equatable, Sendable {
    static let reminder: TimeInterval = 600

    var city: PrayerCity
    var today: PrayerDay
    var next: Prayer
    var nextTime: Date
    var previousTime: Date
    var now: Date

    init(choices: PrayerChoices, now: Date) {
        self.now = now
        let city = choices.city.map(PrayerCity.named) ?? .nearby
        self.city = city
        let days = [-1, 0, 1].map { Self.day($0, from: now, city: city, choices: choices) }
        today = days[1]
        let all = days.flatMap { day in Prayer.prayers.map { ($0, day[$0]) } }
        let index = all.firstIndex { $0.1 > now } ?? all.count - 1
        (next, nextTime) = all[index]
        previousTime = all[max(0, index - 1)].1
    }

    static func day(_ offset: Int, from now: Date, city: PrayerCity, choices: PrayerChoices) -> PrayerDay {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = city.timeZone
        let date = calendar.date(byAdding: .day, value: offset, to: now) ?? now
        return PrayerEngine.day(containing: date, city: city, method: city.method, hanafi: choices.hanafi, adjust: choices.adjust)
    }

    /// How much of the time since the last prayer has passed.
    var percent: Double {
        let length = nextTime.timeIntervalSince(previousTime)
        return length <= 0 ? 0 : min(max(now.timeIntervalSince(previousTime) / length * 100, 0), 100)
    }

    /// Rounded up, so it says one minute until the time really comes.
    var remaining: String { Format.duration(minutes: max(1, Int((nextTime.timeIntervalSince(now) / 60).rounded(.up)))) }

    func clock(_ date: Date) -> String { Format.time(date, in: city.timeZone) }

    func hijri(offset: Int) -> String {
        var calendar = Calendar(identifier: .islamicUmmAlQura)
        calendar.timeZone = city.timeZone
        let formatter = DateFormatter()
        formatter.locale = Language.current.locale
        formatter.calendar = calendar
        formatter.timeZone = city.timeZone
        formatter.setLocalizedDateFormatFromTemplate("dMMMMy")
        return formatter.string(from: calendar.date(byAdding: .day, value: offset, to: now) ?? now)
    }

    /// The moment to speak up about, if this is one: ten minutes before, or the time itself.
    struct Cue: Equatable, Sendable {
        var prayer: Prayer
        var isNow: Bool
        var text: String
    }

    var cue: Cue? {
        if let current = Prayer.prayers.first(where: { (0..<60).contains(now.timeIntervalSince(today[$0])) }) {
            return Cue(prayer: current, isNow: true, text: "\(current.title) · \(clock(today[current]))")
        }
        return nextTime.timeIntervalSince(now) <= Self.reminder
            ? Cue(prayer: next, isNow: false, text: L("%@ in %@", next.title, remaining)) : nil
    }
}

/// Hands the coming alerts to macOS, so they arrive even while Brewbar is busy. A plain sound, not a recording.
@MainActor
final class PrayerAlerts {
    private static let prefix = "prayer-"
    private var scheduled: [String] = []

    struct Alert: Equatable {
        var id: String
        var title: String
        var body: String
        var date: Date
    }

    static func upcoming(_ choices: PrayerChoices, now: Date) -> [Alert] {
        let city = choices.city.map(PrayerCity.named) ?? .nearby
        return (0...3).flatMap { offset -> [Alert] in
            let day = PrayerInfo.day(offset, from: now, city: city, choices: choices)
            return Prayer.prayers.filter(choices.alerts.contains).flatMap { prayer -> [Alert] in
                let date = day[prayer], clock = Format.time(date, in: city.timeZone), key = "\(prefix)\(Int(date.timeIntervalSince1970))"
                var result = [Alert(id: key, title: prayer.title, body: "\(clock) · \(city.title)", date: date)]
                if choices.remindsBefore {
                    result.append(Alert(id: key + "-before", title: L("%@ in %@", prayer.title, Format.duration(minutes: 10)),
                                        body: "\(clock) · \(city.title)", date: date.addingTimeInterval(-PrayerInfo.reminder)))
                }
                return result
            }
        }.filter { $0.date > now }
    }

    func schedule(_ choices: PrayerChoices, now: Date = Date()) {
        let alerts = Self.upcoming(choices, now: now), signature = alerts.map { "\($0.id)\($0.title)\($0.body)" }
        guard signature != scheduled else { return }
        let hadAlerts = !scheduled.isEmpty
        scheduled = signature
        // Nothing to add and nothing to remove: leave the notification system alone.
        guard !alerts.isEmpty || hadAlerts else { return }
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { requests in
            let old = requests.map(\.identifier).filter { $0.hasPrefix("prayer-") }
            let center = UNUserNotificationCenter.current()
            center.removePendingNotificationRequests(withIdentifiers: old)
            for alert in alerts {
                let content = UNMutableNotificationContent()
                content.title = alert.title
                content.body = alert.body
                content.sound = .default
                let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: alert.date)
                center.add(UNNotificationRequest(identifier: alert.id, content: content,
                                                 trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
            }
        }
    }

    /// Asked for only when the user turns the first alert on.
    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }
}
