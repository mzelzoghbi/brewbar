import AppKit

/// Pages of System Settings, for things macOS does not let an app change by itself.
enum SystemSettings: String {
    case battery = "com.apple.Battery-Settings.extension"
    case wifi = "com.apple.wifi-settings-extension"
    case bluetooth = "com.apple.BluetoothSettings"
    case network = "com.apple.Network-Settings.extension"
    case location = "com.apple.settings.PrivacySecurity.extension?Privacy_LocationServices"

    case screenRecording = "com.apple.settings.PrivacySecurity.extension?Privacy_ScreenCapture"
    case notifications = "com.apple.Notifications-Settings.extension"

    func open() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:\(rawValue)")!)
    }
}
