import AppKit
import IOKit.ps

/// Fills the store. Slow while only the icon shows, faster while a surface is open.
@MainActor
final class Sampler {
    static let idleInterval: TimeInterval = 5
    static let activeInterval: TimeInterval = 1.5

    private let store: ReadingStore
    private var processor = ProcessorSampler()
    private var timer: Timer?
    private var powerSource: CFRunLoopSource?
    private var observers: [NSObjectProtocol] = []
    private var lastStorage = Date.distantPast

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
        schedule()

        let context = Unmanaged.passUnretained(self).toOpaque()
        powerSource = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let sampler = Unmanaged<Sampler>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { sampler.readBattery() }
        }, context)?.takeRetainedValue()
        if let powerSource { CFRunLoopAddSource(CFRunLoopGetMain(), powerSource, .commonModes) }

        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification, NSWorkspace.didWakeNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.sample(everything: true) }
            })
        }
    }

    func stop() {
        timer?.invalidate()
        if let powerSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), powerSource, .commonModes) }
        observers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        observers = []
    }

    func readBatteryHealth() {
        Task { if let health = await BatteryHealth.read() { store.batteryHealth = health } }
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
        store.memory = MemoryInfo.read()
        // Battery changes arrive by themselves. Watts do not, so refresh them while someone is looking.
        if everything || isActive { readBattery() }
        if everything || Date().timeIntervalSince(lastStorage) > 60 {
            lastStorage = Date()
            store.volumes = VolumeInfo.readAll()
        }
    }

    private func readBattery() {
        let info = BatteryInfo.read()
        store.battery = info
        store.hasBattery = info != nil
    }
}
