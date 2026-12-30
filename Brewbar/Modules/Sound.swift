import AudioToolbox
import CoreAudio
import Foundation

struct AudioDevice: Equatable, Identifiable, Sendable {
    var id: AudioObjectID
    var name: String
}

struct SoundInfo: Equatable, Sendable {
    /// 0 to 1. Nil when the device has its own volume, such as a monitor on HDMI.
    var volume: Double?
    var isMuted: Bool
    var output: AudioDevice?
    var input: AudioDevice?
    var outputs: [AudioDevice]
    var inputs: [AudioDevice]
    var isMicrophoneInUse: Bool

    var percent: Double { isMuted ? 0 : (volume ?? 0) * 100 }
    var valueText: String {
        if isMuted { return L("Muted") }
        return volume.map { Format.percent($0 * 100) } ?? "–"
    }
}

/// Volume and devices through Core Audio. Changes arrive by themselves, so nothing here polls.
@MainActor
final class SoundSystem {
    private struct Listener {
        let object: AudioObjectID
        var address: AudioObjectPropertyAddress
        let block: AudioObjectPropertyListenerBlock
    }

    private var listeners: [Listener] = []
    private let onChange: @MainActor @Sendable () -> Void
    private static let system = AudioObjectID(kAudioObjectSystemObject)

    init(onChange: @escaping @MainActor @Sendable () -> Void) {
        self.onChange = onChange
    }

    func start() {
        listen()
    }

    func stop() {
        for var listener in listeners {
            AudioObjectRemovePropertyListenerBlock(listener.object, &listener.address, .main, listener.block)
        }
        listeners = []
    }

    static func read() -> SoundInfo {
        let ids = list(system, kAudioHardwarePropertyDevices)
        func devices(_ scope: AudioObjectPropertyScope) -> [AudioDevice] {
            ids.filter { hasStreams($0, scope) && number($0, kAudioDevicePropertyIsHidden) != 1 }
                .compactMap { id in name(of: id).map { AudioDevice(id: id, name: $0) } }
        }
        let outputs = devices(kAudioObjectPropertyScopeOutput), inputs = devices(kAudioObjectPropertyScopeInput)
        let output = number(system, kAudioHardwarePropertyDefaultOutputDevice)
        let input = number(system, kAudioHardwarePropertyDefaultInputDevice)
        return SoundInfo(
            volume: output.flatMap { volume(of: $0) },
            isMuted: output.flatMap { number($0, kAudioDevicePropertyMute, kAudioObjectPropertyScopeOutput) } == 1,
            output: outputs.first { $0.id == output }, input: inputs.first { $0.id == input },
            outputs: outputs, inputs: inputs, isMicrophoneInUse: isListening(to: inputs.map(\.id)))
    }

    static func setVolume(_ value: Double) {
        guard let device = number(system, kAudioHardwarePropertyDefaultOutputDevice) else { return }
        var volume = Float32(min(max(value, 0), 1))
        var address = Self.address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioObjectPropertyScopeOutput)
        AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &volume)
        if volume > 0 { set(device, kAudioDevicePropertyMute, to: 0, kAudioObjectPropertyScopeOutput) }
    }

    static func setOutput(_ id: AudioObjectID) { set(system, kAudioHardwarePropertyDefaultOutputDevice, to: id) }
    static func setInput(_ id: AudioObjectID) { set(system, kAudioHardwarePropertyDefaultInputDevice, to: id) }

    // MARK: Listening for changes

    private func listen() {
        stop()
        let restart: @MainActor @Sendable () -> Void = { [weak self] in
            self?.listen()
            self?.onChange()
        }
        for selector in [kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultOutputDevice, kAudioHardwarePropertyDefaultInputDevice] {
            add(Self.system, Self.address(selector), restart)
        }
        if let output = Self.number(Self.system, kAudioHardwarePropertyDefaultOutputDevice) {
            for selector in [kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyMute] {
                add(output, Self.address(selector, kAudioObjectPropertyScopeOutput), onChange)
            }
        }
        for id in Self.list(Self.system, kAudioHardwarePropertyDevices) where Self.hasStreams(id, kAudioObjectPropertyScopeInput) {
            add(id, Self.address(kAudioDevicePropertyDeviceIsRunningSomewhere), onChange)
        }
    }

    private func add(_ object: AudioObjectID, _ address: AudioObjectPropertyAddress, _ action: @escaping @MainActor @Sendable () -> Void) {
        var address = address
        guard AudioObjectHasProperty(object, &address) else { return }
        let block: AudioObjectPropertyListenerBlock = { @Sendable _, _ in MainActor.assumeIsolated { action() } }
        if AudioObjectAddPropertyListenerBlock(object, &address, .main, block) == noErr {
            listeners.append(Listener(object: object, address: address, block: block))
        }
    }

    // MARK: Core Audio properties

    private static func address(_ selector: AudioObjectPropertySelector,
                                _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func number(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                               _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> UInt32? {
        var address = address(selector, scope), value: UInt32 = 0, size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    private static func set(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, to value: UInt32,
                            _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) {
        var address = address(selector, scope), value = value
        AudioObjectSetPropertyData(object, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
    }

    private static func list(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> [AudioObjectID] {
        var address = address(selector), size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(object, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return Array(ids.prefix(Int(size) / MemoryLayout<AudioObjectID>.size))
    }

    private static func hasStreams(_ device: AudioObjectID, _ scope: AudioObjectPropertyScope) -> Bool {
        var address = address(kAudioDevicePropertyStreams, scope), size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size) == noErr && size > 0
    }

    private static func name(of device: AudioObjectID) -> String? {
        var address = address(kAudioObjectPropertyName), size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var name: Unmanaged<CFString>?
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &name) == noErr else { return nil }
        return name?.takeRetainedValue() as String?
    }

    private static func volume(of device: AudioObjectID) -> Double? {
        var address = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioObjectPropertyScopeOutput)
        var isSettable: DarwinBoolean = false
        guard AudioObjectHasProperty(device, &address),
              AudioObjectIsPropertySettable(device, &address, &isSettable) == noErr, isSettable.boolValue else { return nil }
        var value: Float32 = 0, size = UInt32(MemoryLayout<Float32>.size)
        return AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr ? Double(value) : nil
    }

    /// Whether any app is recording. A device that also plays sound counts only when an app really reads from it.
    private static func isListening(to inputs: [AudioObjectID]) -> Bool {
        let running = inputs.filter { number($0, kAudioDevicePropertyDeviceIsRunningSomewhere) == 1 }
        if running.isEmpty { return false }
        if running.contains(where: { !hasStreams($0, kAudioObjectPropertyScopeOutput) }) { return true }
        guard #available(macOS 14.2, *) else { return false }
        return list(system, kAudioHardwarePropertyProcessObjectList).contains { number($0, kAudioProcessPropertyIsRunningInput) == 1 }
    }
}
