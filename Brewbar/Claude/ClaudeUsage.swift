import Foundation

/// The two limits Claude Code reports to its status line command, as our small script saved them.
/// https://code.claude.com/docs/en/statusline
struct ClaudeUsage: Equatable, Sendable {
    struct Window: Equatable, Sendable {
        var percent: Double
        var resetsAt: Date
    }

    var session: Window?
    var week: Window?
    /// When Claude Code last said something.
    var savedAt: Date

    static let sessionLength: TimeInterval = 5 * 3600

    static func parse(_ data: Data) -> ClaudeUsage? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let at = root["at"] as? Double, let limits = root["limits"] as? [String: Any] else { return nil }
        func window(_ key: String) -> Window? {
            guard let part = limits[key] as? [String: Any], let used = part["used_percentage"] as? Double,
                  let reset = part["resets_at"] as? Double else { return nil }
            return Window(percent: min(max(used, 0), 100), resetsAt: Date(timeIntervalSince1970: reset))
        }
        let usage = ClaudeUsage(session: window("five_hour"), week: window("seven_day"), savedAt: Date(timeIntervalSince1970: at))
        return usage.session == nil && usage.week == nil ? nil : usage
    }

    /// After its reset time a window is empty again, whatever the last report said.
    static func percent(_ window: Window?, now: Date) -> Double? {
        window.map { $0.resetsAt <= now ? 0 : $0.percent }
    }

    /// The numbers only move while Claude Code is used, so say when they are old.
    func age(now: Date) -> String? {
        let minutes = Int(now.timeIntervalSince(savedAt) / 60)
        return minutes < 30 ? nil : L("As of %@ ago", Format.uptime(TimeInterval(minutes * 60)))
    }

    func headline(_ window: Window, now: Date) -> String {
        if window.resetsAt <= now { return L("New session") }
        return age(now: now) ?? Self.resetText(window, now: now)
    }

    /// "Resets in 1h 48m", or the day when it is far away.
    static func resetText(_ window: Window, now: Date) -> String {
        let seconds = window.resetsAt.timeIntervalSince(now)
        if seconds <= 0 { return L("New session") }
        return seconds < 86400 ? L("Resets in %@", Format.duration(minutes: max(1, Int((seconds / 60).rounded(.up)))))
            : L("Resets %@", Format.weekdayTime(window.resetsAt))
    }

    enum Pace: Equatable, Sendable {
        case endsAt(percent: Double)
        case runsOut(Date)
    }

    /// Where the session is heading. Nil in the first 20 minutes, when any guess would be noise.
    func pace(now: Date) -> Pace? {
        guard let session, session.resetsAt > now, session.percent > 0 else { return nil }
        let elapsed = Self.sessionLength - session.resetsAt.timeIntervalSince(savedAt)
        guard elapsed >= 20 * 60, elapsed <= Self.sessionLength else { return nil }
        let end = session.percent / elapsed * Self.sessionLength
        guard end > 100 else { return .endsAt(percent: end) }
        return .runsOut(savedAt.addingTimeInterval((100 - session.percent) / session.percent * elapsed))
    }
}

/// Tokens by day and by model, from a file Claude Code keeps for itself. Its format may change, so anything odd hides it.
struct ClaudeHistory: Equatable, Sendable {
    struct Day: Equatable, Sendable, Identifiable {
        var date: Date
        var tokens: Double
        var id: Date { date }
    }

    struct Model: Equatable, Sendable, Identifiable {
        var name: String
        var tokens: Double
        var id: String { name }
    }

    /// The last seven days, today last.
    var days: [Day]
    var models: [Model]
    var total: Double { days.reduce(0) { $0 + $1.tokens } }

    static func parse(_ data: Data, now: Date, calendar: Calendar = .current) -> ClaudeHistory? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = root["dailyModelTokens"] as? [[String: Any]] else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        let byDate = Dictionary(list.compactMap { entry in
            (entry["date"] as? String).map { ($0, entry["tokensByModel"] as? [String: Double] ?? [:]) }
        }, uniquingKeysWith: { $1 })

        var days: [Day] = [], models: [String: Double] = [:]
        for back in (0..<7).reversed() {
            guard let date = calendar.date(byAdding: .day, value: -back, to: now) else { return nil }
            let tokens = byDate[formatter.string(from: date)] ?? [:]
            days.append(Day(date: date, tokens: tokens.values.reduce(0, +)))
            models.merge(tokens, uniquingKeysWith: +)
        }
        let history = ClaudeHistory(days: days, models: models.filter { $0.value > 0 }.map { Model(name: title($0.key), tokens: $0.value) }
            .sorted { $0.tokens > $1.tokens })
        return history.total > 0 ? history : nil
    }

    /// "claude-opus-4-7" becomes "Opus 4.7". A date at the end goes.
    static func title(_ id: String) -> String {
        var parts = id.split(separator: "-").map(String.init)
        if parts.first == "claude" { parts.removeFirst() }
        if let last = parts.last, last.count == 8, Int(last) != nil { parts.removeLast() }
        let numbers = parts.filter { Int($0) != nil }, words = parts.filter { Int($0) == nil }
        return (words.map(\.capitalized) + (numbers.isEmpty ? [] : [numbers.joined(separator: ".")])).joined(separator: " ")
    }
}
