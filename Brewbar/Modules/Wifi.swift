import AppKit
import CoreLocation
import CoreWLAN
import Darwin

struct WifiInfo: Equatable, Sendable {
    enum Strength: Sendable { case strong, good, weak }

    var isOn: Bool
    /// Nil when not connected, and also when macOS keeps the name to itself. See `isConnected`.
    var name: String?
    var isConnected: Bool
    /// Signal in dBm: about -30 beside the router, about -90 at the edge.
    var signal: Int
    var channel: Int?
    var speed: Double
    var address: String?

    var percent: Double { isOn && isConnected ? Self.percent(signal: signal) : 0 }

    static func percent(signal: Int) -> Double { min(max(Double(signal + 100) * 2, 0), 100) }

    static func strength(signal: Int) -> Strength { signal >= -60 ? .strong : signal >= -72 ? .good : .weak }

    static func strengthText(signal: Int) -> String {
        switch strength(signal: signal) {
        case .strong: L("Strong")
        case .good: L("Good")
        case .weak: L("Weak")
        }
    }

    var valueText: String {
        guard isOn else { return L("Off") }
        return isConnected ? Self.strengthText(signal: signal) : L("On")
    }

    var headline: String {
        guard isOn else { return L("Wi-Fi is off") }
        return isConnected ? name ?? L("Connected") : L("Not connected")
    }

    var detail: String {
        guard isOn, isConnected else { return "" }
        var parts = [address].compactMap { $0 }
        if let channel { parts.append(L("channel %@", "\(channel)")) }
        if speed > 0 { parts.append(Format.megabits(speed)) }
        return parts.joined(separator: Language.current.isRightToLeft ? "، " : ", ")
    }

    /// Nil on a Mac without Wi-Fi.
    static func read() -> WifiInfo? {
        guard let interface = CWWiFiClient.shared().interface() else { return nil }
        let signal = interface.rssiValue()
        return WifiInfo(
            isOn: interface.powerOn(), name: interface.ssid(), isConnected: signal != 0 && interface.transmitRate() > 0,
            signal: signal, channel: interface.wlanChannel()?.channelNumber, speed: interface.transmitRate(),
            address: interface.interfaceName.flatMap(NetworkInfo.address(of:)))
    }

    static func setPower(_ isOn: Bool) throws {
        try CWWiFiClient.shared().interface()?.setPower(isOn)
    }
}

struct NearbyNetwork: Equatable, Identifiable, Sendable {
    var id: String { name }
    var name: String
    var signal: Int

    /// Takes a few seconds. Names are only there after the user allows Location.
    static func scan() async -> [NearbyNetwork] {
        await Task.detached(priority: .userInitiated) {
            let found = (try? CWWiFiClient.shared().interface()?.scanForNetworks(withSSID: nil)) ?? []
            return merge(found.compactMap { network in network.ssid.map { NearbyNetwork(name: $0, signal: network.rssiValue) } })
        }.value
    }

    /// One row for each name, strongest first. A network with several access points shows its best one.
    static func merge(_ networks: [NearbyNetwork]) -> [NearbyNetwork] {
        Dictionary(grouping: networks.filter { !$0.name.isEmpty }, by: \.name)
            .compactMap { $0.value.max { $0.signal < $1.signal } }
            .sorted { ($1.signal, $0.name) < ($0.signal, $1.name) }
    }
}

/// macOS treats Wi-Fi names as a location. Brewbar asks only when the user presses the button for it.
@MainActor @Observable
final class LocationAccess: NSObject, @preconcurrency CLLocationManagerDelegate {
    private(set) var status = CLAuthorizationStatus.notDetermined
    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        status = manager.authorizationStatus
    }

    var isAllowed: Bool { status == .authorizedAlways }

    func request() {
        if status == .notDetermined {
            NSApp.activate()
            manager.requestWhenInUseAuthorization()
        } else {
            SystemSettings.location.open()
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        status = manager.authorizationStatus
    }
}
