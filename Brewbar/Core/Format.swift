import Foundation

enum Format {
    static func percent(_ value: Double) -> String { "\(Int(value.rounded()))%" }

    static func number(_ value: Double, digits: Int) -> String {
        String(format: "%.\(digits)f", locale: Language.current.locale, value)
    }

    /// Keeps "158 GB" in that order inside right to left text.
    private static func unit(_ number: String, _ unit: String) -> String {
        let text = "\(number) \(unit)"
        return Language.current.isRightToLeft ? "\u{2066}\(text)\u{2069}" : text
    }

    /// Memory, in the 1024 based gigabytes Activity Monitor shows.
    static func memory(_ bytes: UInt64, digits: Int = 1) -> String {
        let gigabytes = Double(bytes) / 1_073_741_824
        return gigabytes >= 0.1 || bytes == 0
            ? unit(number(gigabytes, digits: digits), "GB")
            : unit(number(Double(bytes) / 1_048_576, digits: 0), "MB")
    }

    /// Storage, in the 1000 based units Finder shows.
    static func disk(_ bytes: Int64) -> String {
        let gigabytes = Double(bytes) / 1e9
        if gigabytes >= 1000 { return unit(number(gigabytes / 1000, digits: 1), "TB") }
        return unit(number(gigabytes, digits: gigabytes >= 10 ? 0 : 1), "GB")
    }

    /// Bytes a second: "1.4 MB/s", "48 KB/s"
    static func rate(_ bytes: Double) -> String {
        bytes >= 999_500 ? unit(number(bytes / 1e6, digits: 1), "MB/s") : unit(number(bytes / 1000, digits: 0), "KB/s")
    }

    static func watts(_ value: Double) -> String { unit(number(value, digits: 1), "W") }
    static func megabits(_ value: Double) -> String { unit(number(value, digits: 0), "Mbps") }

    /// "5:18 AM" or "05:18", as the Mac's own clock is set.
    static func time(_ date: Date, in zone: TimeZone = .current) -> String {
        let usesHalfDays = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current)?.contains("a") ?? false
        let formatter = DateFormatter()
        formatter.locale = Language.current.locale
        formatter.timeZone = zone
        formatter.setLocalizedDateFormatFromTemplate(usesHalfDays ? "hmma" : "HHmm")
        return formatter.string(from: date)
    }

    /// "Friday 9:00 AM"
    static func weekdayTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Language.current.locale
        formatter.setLocalizedDateFormatFromTemplate("EEEE")
        return "\(formatter.string(from: date)) \(time(date))"
    }

    /// "9.4M", "820K"
    static func tokens(_ count: Double) -> String {
        count >= 999_500 ? number(count / 1e6, digits: 1) + "M" : number(count / 1000, digits: 0) + "K"
    }

    static func milliseconds(_ value: Double) -> String { unit(number(value, digits: 0), "ms") }

    /// "5h 12m", "40m"
    static func duration(minutes: Int) -> String { time(TimeInterval(minutes * 60), units: [.hour, .minute]) }

    /// "6d 4h", "4h 10m"
    static func uptime(_ seconds: TimeInterval) -> String {
        time(seconds, units: seconds >= 86400 ? [.day, .hour] : [.hour, .minute])
    }

    private static func time(_ seconds: TimeInterval, units: NSCalendar.Unit) -> String {
        let formatter = DateComponentsFormatter()
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Language.current.locale
        formatter.calendar = calendar
        formatter.allowedUnits = units
        formatter.unitsStyle = .abbreviated
        return formatter.string(from: seconds) ?? ""
    }
}
