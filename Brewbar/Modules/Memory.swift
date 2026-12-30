import Darwin
import Foundation

struct MemoryInfo: Equatable, Sendable {
    enum Pressure: Int32, Sendable { case low = 1, high = 2, critical = 4 }

    var total: UInt64
    var apps: UInt64
    var wired: UInt64
    var compressed: UInt64
    var cached: UInt64
    var swap: UInt64
    var pressure: Pressure

    /// The same sum as "Memory Used" in Activity Monitor.
    var used: UInt64 { min(total, apps + wired + compressed) }
    var free: UInt64 { total - min(total, used + cached) }
    var percent: Double { total == 0 ? 0 : Double(used) / Double(total) * 100 }

    static func read() -> MemoryInfo? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }

        var swap = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        sysctlbyname("vm.swapusage", &swap, &size, nil, 0)
        var level: Int32 = 1
        size = MemoryLayout<Int32>.size
        sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0)

        let page = UInt64(getpagesize())
        let purgeable = UInt64(stats.purgeable_count)
        let anonymous = UInt64(stats.internal_page_count)
        return MemoryInfo(
            total: Foundation.ProcessInfo.processInfo.physicalMemory,
            apps: (anonymous - min(anonymous, purgeable)) * page,
            wired: UInt64(stats.wire_count) * page,
            compressed: UInt64(stats.compressor_page_count) * page,
            cached: (UInt64(stats.external_page_count) + purgeable) * page,
            swap: swap.xsu_used,
            pressure: Pressure(rawValue: level) ?? .low)
    }
}
