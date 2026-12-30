import AppKit
import Observation

/// Owns Brewbar's one menu bar icon and keeps it up to date.
/// Pointing at it unfolds readings to its left. A moment appears to its right for a few seconds.
@MainActor
final class StatusItemController: NSObject {
    /// `page` is set when the click landed on an unfolded reading.
    struct Click {
        var page: ReadingID?
        var isRight: Bool
        /// What was clicked, in screen coordinates.
        var frame: NSRect
    }

    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    var onClick: (Click) -> Void = { _ in }

    /// Observed, so a change redraws through the same path as a new reading.
    @Observable final class State {
        var isUnfolded = false
        var moments = MomentQueue()
    }

    private let store: ReadingStore
    private let settings: SettingsStore
    private let state = State()
    private var shown: MenuBarDrawing?
    private var appearanceObserver: NSKeyValueObservation?
    private var hoverDelay: Task<Void, Never>?
    private var foldTimer: Timer?
    private var momentTimer: Timer?
    private var isPanelOpen = false

    init(store: ReadingStore, settings: SettingsStore) {
        self.store = store
        self.settings = settings
        super.init()
        item.autosaveName = "Brewbar"
        guard let button = item.button else { return }
        button.target = self
        button.action = #selector(clicked)
        button.sendAction(on: [.leftMouseDown, .rightMouseDown])
        button.imagePosition = .imageOnly
        let hover = HoverView(frame: button.bounds)
        hover.autoresizingMask = [.width, .height]
        hover.onEnter = { [weak self] in self?.pointerEntered() }
        hover.onExit = { [weak self] in self?.hoverDelay?.cancel() }
        button.addSubview(hover)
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

    func setPanelOpen(_ isOpen: Bool) {
        isPanelOpen = isOpen
        if isOpen { finishMoments() }
        // AppKit clears the highlight when the mouse goes up, so set it after that.
        // Unfolded, one highlight across every reading would say nothing.
        DispatchQueue.main.async { self.item.button?.highlight(self.isPanelOpen && !self.state.isUnfolded) }
    }

    @objc private func clicked() {
        var click = Click(page: nil, isRight: NSApp.currentEvent?.type == .rightMouseDown, frame: frame)
        if let shown, state.isUnfolded {
            let start = click.frame.midX - shown.width / 2
            if let hit = shown.reading(at: NSEvent.mouseLocation.x - start) {
                click.page = hit.id
                click.frame = NSRect(x: start + hit.x, y: click.frame.minY, width: hit.width, height: click.frame.height)
            }
        }
        hoverDelay?.cancel()
        onClick(click)
    }

    // MARK: Moments

    func say(_ moment: Moment) {
        guard !settings.choices.silenced.contains(moment.kind), !isPanelOpen, !state.isUnfolded else { return }
        if state.moments.add(moment) { startMomentTimer() }
    }

    private func startMomentTimer() {
        momentTimer?.invalidate()
        momentTimer = Timer.scheduledTimer(withTimeInterval: MomentQueue.seconds, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.state.moments.advance()
                if self.state.moments.current != nil { self.startMomentTimer() }
            }
        }
        if let text = state.moments.current?.text {
            NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                                 userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.low.rawValue])
        }
    }

    private func finishMoments() {
        momentTimer?.invalidate()
        if state.moments.current != nil { state.moments.clear() }
    }

    // MARK: Unfolding

    private func pointerEntered() {
        guard !state.isUnfolded, !settings.choices.unfold.isEmpty else { return }
        hoverDelay?.cancel()
        // A pointer that is only passing by changes nothing.
        hoverDelay = Task {
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled, !isPanelOpen, frame.contains(NSEvent.mouseLocation) else { return }
            unfold()
        }
    }

    private func unfold() {
        finishMoments()
        state.isUnfolded = true
        // Exit events get lost when the item changes width, so look at the pointer instead.
        foldTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.isPanelOpen,
                      !self.frame.insetBy(dx: -6, dy: -4).contains(NSEvent.mouseLocation) else { return }
                self.fold()
            }
        }
    }

    private func fold() {
        foldTimer?.invalidate()
        foldTimer = nil
        state.isUnfolded = false
    }

    /// macOS hides an item that does not fit beside the notch, so leave out readings until it does.
    static func fitting(_ labels: [MenuBarDrawing.Label], room: CGFloat) -> [MenuBarDrawing.Label] {
        var used: CGFloat = 0
        return Array(labels.reversed().prefix { label in
            used += MenuBarDrawing.width(of: label)
            return used <= room
        }.reversed())
    }

    private var room: CGFloat {
        guard let screen = item.button?.window?.screen ?? NSScreen.main else { return 0 }
        // Without a notch the other side belongs to the menus of the app in front.
        let edge = screen.auxiliaryTopRightArea?.minX ?? screen.frame.midX
        return frame.maxX - edge - 60
    }

    // MARK: Drawing

    /// Redraws now, and again whenever anything read while drawing changes.
    private func track() {
        withObservationTracking { redraw() } onChange: { [weak self] in
            Task { @MainActor in self?.track() }
        }
    }

    private func redraw() {
        guard let button = item.button else { return }
        _ = settings.choices
        let style = settings.icon
        let readings = store.slots(for: style).map(store.reading)

        let stepped = readings.map { reading in
            // Values move in steps of 2 percent, about the smallest step you can see.
            Reading(id: reading.id, percent: reading.percent.map { ($0 / 2).rounded() * 2 }, valueText: "")
        }
        var next = MenuBarDrawing(glyph: Glyph(style: style, readings: stepped, dark: button.effectiveAppearance.isDark),
                                  glyphHeight: style.points, number: style.showsNumber ? readings[0].valueText : nil)
        if state.isUnfolded {
            let labels = settings.choices.unfold.filter(store.available.contains).map { id in
                MenuBarDrawing.Label(id: id, icon: id.icon, tint: id.tint, text: store.reading(id).valueText)
            }
            // Decide what fits once, so readings do not come and go while the pointer is on them.
            let kept = shown?.unfolded.compactMap(\.id) ?? []
            next.unfolded = kept.isEmpty ? Self.fitting(labels, room: room) : labels.filter { $0.id.map(kept.contains) ?? false }
        } else if let moment = state.moments.current {
            next.moment = MenuBarDrawing.Label(id: nil, icon: moment.icon, tint: moment.tint, text: moment.text)
        }
        button.setAccessibilityLabel("Brewbar. " + readings.map(\.spokenText).joined(separator: ", "))
        guard next != shown else { return }
        shown = next
        button.image = next.image()
    }
}

/// Notices the pointer without taking clicks from the button below it.
private final class HoverView: NSView {
    var onEnter: () -> Void = {}
    var onExit: () -> Void = {}

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { onEnter() }
    override func mouseExited(with event: NSEvent) { onExit() }
}
