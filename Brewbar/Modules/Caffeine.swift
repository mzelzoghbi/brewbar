import Foundation
import IOKit.pwr_mgt
import Observation

/// Keeps the screen and the Mac awake. macOS lets go by itself if Brewbar quits.
@MainActor @Observable
final class Caffeine {
    enum State: Equatable {
        case off
        case until(Date)
        case untilStopped
    }

    static let choices: [TimeInterval] = [1800, 3600, 7200, 14400]

    private(set) var state = State.off
    @ObservationIgnored private var assertion = IOPMAssertionID(0)
    @ObservationIgnored private var timer: Timer?

    var isOn: Bool { state != .off }

    /// Nil keeps going until the user stops it. False when macOS refuses.
    @discardableResult
    func start(for duration: TimeInterval?) -> Bool {
        stop()
        guard IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                          "Brewbar Caffeine" as CFString, &assertion) == kIOReturnSuccess else { return false }
        guard let duration else {
            state = .untilStopped
            return true
        }
        let end = Date().addingTimeInterval(duration)
        state = .until(end)
        let timer = Timer(fire: end, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.stop() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        return true
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        if assertion != 0 { IOPMAssertionRelease(assertion) }
        assertion = 0
        if state != .off { state = .off }
    }

    func valueText(now: Date) -> String {
        switch state {
        case .off: L("Off")
        case .untilStopped: L("On")
        case .until(let end): Format.duration(minutes: max(1, Int((end.timeIntervalSince(now) / 60).rounded(.up))))
        }
    }
}
