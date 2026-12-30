import Foundation
import IOKit
import IOKit.hid

/// Read through macOS's own report, which needs no Bluetooth permission.
struct BluetoothInfo: Equatable, Sendable {
    struct Device: Equatable, Identifiable, Sendable {
        var id: String { name }
        var name: String
        /// Nil when the device does not say.
        var battery: Int?
        var isLow: Bool { (battery ?? 100) <= 20 }
    }

    var isOn: Bool
    /// Connected devices only.
    var devices: [Device]

    static func parse(_ data: Data) -> BluetoothInfo? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let report = (root["SPBluetoothDataType"] as? [[String: Any]])?.first,
              let controller = report["controller_properties"] as? [String: Any] else { return nil }
        let connected = report["device_connected"] as? [[String: [String: Any]]] ?? []
        return BluetoothInfo(
            isOn: controller["controller_state"] as? String == "attrib_on",
            devices: connected.flatMap { $0 }.map { name, details in
                func level(_ part: String) -> Int? {
                    (details["device_batteryLevel\(part)"] as? String).flatMap { Int($0.filter(\.isNumber)) }
                }
                // Earbuds report each side. The emptier one is the one that matters.
                return Device(name: name, battery: level("Main") ?? [level("Left"), level("Right")].compactMap { $0 }.min())
            }.sorted { $0.name < $1.name })
    }

    static func read() async -> BluetoothInfo? {
        await SystemReport.read("SPBluetoothDataType").flatMap(parse)
    }
}

/// Calls back when a keyboard, mouse or similar comes or goes, over any connection.
@MainActor
final class AccessoryWatcher {
    private var port: IONotificationPortRef?
    private var iterators: [io_iterator_t] = []
    private let onChange: () -> Void

    init(onChange: @escaping () -> Void) {
        self.onChange = onChange
    }

    func start() {
        guard port == nil, let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        self.port = port
        IONotificationPortSetDispatchQueue(port, .main)
        let context = Unmanaged.passUnretained(self).toOpaque()
        for kind in [kIOFirstMatchNotification, kIOTerminatedNotification] {
            var iterator: io_iterator_t = 0
            IOServiceAddMatchingNotification(port, kind, IOServiceMatching(kIOHIDDeviceKey), { context, iterator in
                AccessoryWatcher.drain(iterator)
                guard let context else { return }
                let watcher = Unmanaged<AccessoryWatcher>.fromOpaque(context).takeUnretainedValue()
                MainActor.assumeIsolated { watcher.onChange() }
            }, context, &iterator)
            Self.drain(iterator)
            iterators.append(iterator)
        }
    }

    func stop() {
        iterators.forEach { IOObjectRelease($0) }
        iterators = []
        if let port { IONotificationPortDestroy(port) }
        port = nil
    }

    /// Emptying the iterator is also what arms the next notification.
    nonisolated private static func drain(_ iterator: io_iterator_t) {
        while case let service = IOIteratorNext(iterator), service != 0 { IOObjectRelease(service) }
    }
}
