import Darwin
import Foundation

struct ProcessorInfo: Equatable, Sendable {
    enum Heat: Sendable {
        case cool, warm, hot

        var title: String {
            switch self {
            case .cool: L("Running cool")
            case .warm: L("Getting warm")
            case .hot: L("Running hot")
            }
        }

        static var current: Heat {
            switch Foundation.ProcessInfo.processInfo.thermalState {
            case .nominal: .cool
            case .fair: .warm
            default: .hot
            }
        }
    }

    var percent: Double
    var load: [Double]
    var uptime: TimeInterval
    var cores: Int
    var heat: Heat
}

/// Busy time is the difference between two looks at the kernel's counters.
struct ProcessorSampler {
    struct Ticks: Equatable, Sendable {
        var busy: UInt64
        var idle: UInt64
    }

    private var last: Ticks?

    /// Nil when no time has passed, for instance on the very first look.
    static func percent(from old: Ticks, to new: Ticks) -> Double? {
        let busy = Double(new.busy &- old.busy), idle = Double(new.idle &- old.idle)
        guard new.busy >= old.busy, new.idle >= old.idle, busy + idle > 0 else { return nil }
        return busy / (busy + idle) * 100
    }

    mutating func read() -> ProcessorInfo? {
        guard let now = Self.ticks() else { return nil }
        defer { last = now }
        guard let last, let percent = Self.percent(from: last, to: now) else { return nil }
        var load = [0.0, 0, 0]
        getloadavg(&load, 3)
        let process = Foundation.ProcessInfo.processInfo
        var boot = timeval()
        var size = MemoryLayout<timeval>.size
        sysctlbyname("kern.boottime", &boot, &size, nil, 0)
        return ProcessorInfo(
            percent: percent, load: load,
            uptime: Date().timeIntervalSince1970 - Double(boot.tv_sec),
            cores: process.processorCount,
            heat: .current)
    }

    private static func ticks() -> Ticks? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let (user, system, idle, nice) = info.cpu_ticks
        return Ticks(busy: UInt64(user) + UInt64(system) + UInt64(nice), idle: UInt64(idle))
    }
}
