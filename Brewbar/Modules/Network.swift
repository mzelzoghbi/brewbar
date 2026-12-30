import Darwin
import Foundation
import Network

struct NetworkInfo: Equatable, Sendable {
    /// Bytes a second.
    var down: Double
    var up: Double

    /// The needle reaches the end at about 7 MB/s, enough to see ordinary use move it.
    var percent: Double { min(down / 1e6 * 14, 100) }

    /// The IPv4 address of one interface.
    static func address(of name: String) -> String? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return nil }
        defer { freeifaddrs(list) }
        for pointer in sequence(first: list, next: { $0?.pointee.ifa_next }).compactMap({ $0 }) {
            guard let address = pointer.pointee.ifa_addr, address.pointee.sa_family == UInt8(AF_INET),
                  String(cString: pointer.pointee.ifa_name) == name else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0
            else { continue }
            return host.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }
        }
        return nil
    }
}

/// What the Mac is connected through.
struct Connection: Equatable, Sendable {
    enum Kind: Sendable { case wifi, ethernet, other }
    var isOnline: Bool
    var kind: Kind?
    var address: String?

    var title: String {
        guard isOnline else { return L("Not connected") }
        return switch kind {
        case .wifi: L("Wi-Fi")
        case .ethernet: L("Ethernet")
        default: L("Connected")
        }
    }

    init(isOnline: Bool, kind: Kind? = nil, address: String? = nil) {
        self.isOnline = isOnline
        self.kind = kind
        self.address = address
    }

    init(_ path: NWPath) {
        let interface = path.availableInterfaces.first { path.usesInterfaceType($0.type) && $0.type != .loopback }
        isOnline = path.status == .satisfied
        kind = switch interface?.type {
        case .wifi: .wifi
        case .wiredEthernet: .ethernet
        case nil: nil
        default: .other
        }
        address = interface.flatMap { NetworkInfo.address(of: $0.name) }
    }
}

/// Speed is the difference between two looks at the byte counters of the network ports.
struct NetworkSampler {
    struct Counter: Equatable, Sendable {
        var received: UInt64
        var sent: UInt64
    }

    private var last: (counters: [String: Counter], time: TimeInterval)?

    /// Ports that appeared or restarted in between count as zero, never as a huge burst.
    static func rate(from old: [String: Counter], to new: [String: Counter], seconds: Double) -> NetworkInfo? {
        guard seconds > 0 else { return nil }
        var down = 0.0, up = 0.0
        for (name, now) in new {
            guard let before = old[name] else { continue }
            if now.received >= before.received { down += Double(now.received - before.received) }
            if now.sent >= before.sent { up += Double(now.sent - before.sent) }
        }
        return NetworkInfo(down: down / seconds, up: up / seconds)
    }

    mutating func read() -> NetworkInfo? {
        let now = ProcessInfo.processInfo.systemUptime, counters = Self.counters()
        defer { last = (counters, now) }
        guard let last else { return nil }
        return Self.rate(from: last.counters, to: counters, seconds: now - last.time)
    }

    /// Only the real ports, named en0, en1 and so on. A VPN's traffic passes through them too, so it is not counted twice.
    private static func counters() -> [String: Counter] {
        var query = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var length = 0
        guard sysctl(&query, 6, nil, &length, nil, 0) == 0, length > 0 else { return [:] }
        var buffer = [UInt8](repeating: 0, count: length)
        guard sysctl(&query, 6, &buffer, &length, nil, 0) == 0 else { return [:] }
        var result: [String: Counter] = [:]
        buffer.withUnsafeBytes { bytes in
            var offset = 0
            while offset + MemoryLayout<if_msghdr>.size <= length {
                let header = bytes.loadUnaligned(fromByteOffset: offset, as: if_msghdr.self)
                guard header.ifm_msglen > 0 else { return }
                if Int32(header.ifm_type) == RTM_IFINFO2, offset + MemoryLayout<if_msghdr2>.size <= length {
                    let info = bytes.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self)
                    var name = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
                    if if_indextoname(UInt32(info.ifm_index), &name) != nil {
                        let text = name.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }
                        if text.hasPrefix("en") {
                            result[text] = Counter(received: info.ifm_data.ifi_ibytes, sent: info.ifm_data.ifi_obytes)
                        }
                    }
                }
                offset += Int(header.ifm_msglen)
            }
        }
        return result
    }
}
