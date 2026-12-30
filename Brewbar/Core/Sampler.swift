import AppKit
import IOKit.ps
import Network

/// Fills the store. Slow while only the icon shows, faster while a surface is open.
/// Battery, sound, connection and accessories report changes by themselves.
@MainActor
final class Sampler {
    static let idleInterval: TimeInterval = 5
    static let activeInterval: TimeInterval = 1.5

    var onMoment: (Moment) -> Void = { _ in }

    private let store: ReadingStore
    private var processor = ProcessorSampler()
    private var network = NetworkSampler()
    private var timer: Timer?
    private var powerSource: CFRunLoopSource?
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var lastStorage = Date.distantPast
    private var lastBluetooth = Date.distantPast
    private var lastFacts = MomentFacts()
    private var pathMonitor: NWPathMonitor?
    private var pathDelay: Task<Void, Never>?
    private var bluetoothDelay: Task<Void, Never>?
    private lazy var sound = SoundSystem { [weak self] in self?.readSound() }
    private lazy var accessories = AccessoryWatcher { [weak self] in self?.accessoriesChanged() }

    /// True while something on screen shows live values.
    var isActive = false {
        didSet {
            guard isActive != oldValue else { return }
            if isActive { sample(everything: true) }
            schedule()
        }
    }

    init(store: ReadingStore) {
        self.store = store
    }

    func start() {
        sample(everything: true)
        readSound()
        sound.start()
        accessories.start()
        schedule()

        let context = Unmanaged.passUnretained(self).toOpaque()
        powerSource = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let sampler = Unmanaged<Sampler>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { sampler.readBattery() }
        }, context)?.takeRetainedValue()
        if let powerSource { CFRunLoopAddSource(CFRunLoopGetMain(), powerSource, .commonModes) }

        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification, NSWorkspace.didWakeNotification] {
            observe(workspace, name) { $0.sample(everything: true) }
        }
        observe(.default, ProcessInfo.thermalStateDidChangeNotification) { $0.sample(everything: false) }

        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            let connection = Connection(path)
            Task { @MainActor in self?.connectionChanged(connection) }
        }
        monitor.start(queue: .main)
        pathMonitor = monitor
    }

    func stop() {
        timer?.invalidate()
        sound.stop()
        accessories.stop()
        pathMonitor?.cancel()
        if let powerSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), powerSource, .commonModes) }
        observers.forEach { $0.removeObserver($1) }
        observers = []
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name, _ action: @escaping @MainActor (Sampler) -> Void) {
        observers.append((center, center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self.map(action) }
        }))
    }

    func readBatteryHealth() {
        Task { if let health = await BatteryHealth.read() { store.batteryHealth = health } }
    }

    func readBluetooth() {
        lastBluetooth = Date()
        Task {
            guard let info = await BluetoothInfo.read() else { return }
            if info != store.bluetooth { store.bluetooth = info }
            lookForMoments()
        }
    }

    func readSound() {
        let info = SoundSystem.read()
        // A headset arrives as a new output, often before anything else says so.
        if store.sound?.outputs != info.outputs { accessoriesChanged() }
        if info != store.sound { store.sound = info }
        lookForMoments()
    }

    func readWifi() {
        let info = WifiInfo.read()
        if info != store.wifi { store.wifi = info }
        if store.hasWifi != (info != nil) { store.hasWifi = info != nil }
    }

    private func schedule() {
        timer?.invalidate()
        let interval = isActive ? Self.activeInterval : Self.idleInterval
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.sample(everything: false) }
        }
        timer.tolerance = interval * 0.2
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func sample(everything: Bool) {
        if let info = processor.read() { store.addProcessor(info) }
        if let info = network.read() { store.addNetwork(info) }
        store.memory = MemoryInfo.read()
        readWifi()
        // Battery changes arrive by themselves. Watts do not, so refresh them while someone is looking.
        if everything || isActive { readBattery() }
        if everything || Date().timeIntervalSince(lastStorage) > 60 {
            lastStorage = Date()
            store.volumes = VolumeInfo.readAll()
        }
        // Device batteries drain slowly. Connecting and disconnecting is noticed right away.
        if everything || Date().timeIntervalSince(lastBluetooth) > (isActive ? 10 : 300) { readBluetooth() }
        lookForMoments()
    }

    private func readBattery() {
        let info = BatteryInfo.read()
        store.battery = info
        store.hasBattery = info != nil
        lookForMoments()
    }

    /// Reads twice, because a device's battery level arrives a little after the device.
    private func accessoriesChanged() {
        bluetoothDelay?.cancel()
        bluetoothDelay = Task {
            for seconds in [1.5, 5] {
                try? await Task.sleep(for: .seconds(seconds))
                if Task.isCancelled { return }
                readBluetooth()
            }
        }
    }

    /// Networks blink when they change over. Only believe what lasts two seconds.
    private func connectionChanged(_ connection: Connection) {
        pathDelay?.cancel()
        guard store.connection != nil else {
            store.connection = connection
            return lookForMoments()
        }
        pathDelay = Task {
            try? await Task.sleep(for: .seconds(2))
            if Task.isCancelled { return }
            store.connection = connection
            readWifi()
            lookForMoments()
        }
    }

    private func lookForMoments() {
        let facts = store.facts
        facts.moments(since: lastFacts).forEach(onMoment)
        lastFacts = facts
    }
}
