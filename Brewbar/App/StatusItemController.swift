import AppKit
import Observation

/// Owns Brewbar's one menu bar icon and keeps it up to date.
@MainActor
final class StatusItemController: NSObject {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    var onClick: (_ isRight: Bool) -> Void = { _ in }

    private let store: ReadingStore
    private let settings: SettingsStore
    private var shown: Appearance?
    private var appearanceObserver: NSKeyValueObservation?

    /// Everything that changes the drawing. Values move in steps of 2 percent, about the smallest step you can see.
    private struct Appearance: Equatable {
        var glyph: Glyph
        var number: String?
    }

    init(store: ReadingStore, settings: SettingsStore) {
        self.store = store
        self.settings = settings
        super.init()
        item.autosaveName = "Brewbar"
        guard let button = item.button else { return }
        button.target = self
        button.action = #selector(clicked)
        button.sendAction(on: [.leftMouseDown, .rightMouseDown])
        button.imagePosition = .imageLeading
        button.font = .monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
        appearanceObserver = button.observe(\.effectiveAppearance) { [weak self] _, _ in
            Task { @MainActor in self?.redraw() }
        }
        track()
    }

    /// The icon's frame in screen coordinates.
    var frame: NSRect {
        guard let button = item.button, let window = button.window else { return .zero }
        return window.convertToScreen(button.convert(button.bounds, to: nil))
    }

    func setHighlighted(_ isOn: Bool) {
        // AppKit clears the highlight when the mouse goes up, so set it after that.
        DispatchQueue.main.async { self.item.button?.highlight(isOn) }
    }

    @objc private func clicked() {
        onClick(NSApp.currentEvent?.type == .rightMouseDown)
    }

    /// Redraws now, and again whenever anything read while drawing changes.
    private func track() {
        withObservationTracking { redraw() } onChange: { [weak self] in
            Task { @MainActor in self?.track() }
        }
    }

    private func redraw() {
        guard let button = item.button else { return }
        let style = settings.icon
        let readings = store.slots(for: style).map(store.reading)
        button.setAccessibilityLabel("Brewbar. " + readings.map(\.spokenText).joined(separator: ", "))

        let stepped = readings.map { reading in
            var reading = reading
            reading.percent = reading.percent.map { ($0 / 2).rounded() * 2 }
            return reading
        }
        let next = Appearance(glyph: Glyph(style: style, readings: stepped, dark: button.effectiveAppearance.isDark),
                              number: style.showsNumber ? readings[0].valueText : nil)
        guard next != shown else { return }
        shown = next
        button.image = next.glyph.image(size: style.size.points)
        button.title = next.number.map { " \($0)" } ?? ""
    }
}
