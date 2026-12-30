import Foundation

enum Format {
    static func percent(_ value: Double) -> String { "\(Int(value.rounded()))%" }

    /// Memory, in the 1024 based gigabytes Activity Monitor shows.
    static func memory(_ bytes: UInt64) -> String {
        let gigabytes = Double(bytes) / 1_073_741_824
        return gigabytes >= 0.1 || bytes == 0
            ? String(format: "%.1f GB", gigabytes)
            : String(format: "%.0f MB", Double(bytes) / 1_048_576)
    }

    /// Storage, in the 1000 based units Finder shows.
    static func disk(_ bytes: Int64) -> String {
        let gigabytes = Double(bytes) / 1e9
        if gigabytes >= 1000 { return String(format: "%.1f TB", gigabytes / 1000) }
        if gigabytes >= 10 { return String(format: "%.0f GB", gigabytes) }
        return String(format: "%.1f GB", gigabytes)
    }

    /// "5h 12m", "40m"
    static func duration(minutes: Int) -> String {
        minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(minutes)m"
    }

    /// "6d 4h", "4h 10m"
    static func uptime(_ seconds: TimeInterval) -> String {
        let hours = Int(seconds) / 3600
        return hours >= 24 ? "\(hours / 24)d \(hours % 24)h" : duration(minutes: Int(seconds) / 60)
    }
}
