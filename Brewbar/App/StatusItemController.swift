import AppKit
import Observation

/// Owns Brewbar's one menu bar icon and keeps it up to date.
/// Pointing at it unfolds readings to its left. A moment appears there too, for a few seconds.
///
/// macOS moves an item about while its width changes. So while anything is unfolded the item itself is an empty,
/// wider space that only makes room and takes the clicks, and `UnfoldOverlay` draws on top of it.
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
    private let overlay = UnfoldOverlay()
    private var spacer: CGFloat = 0
    private var opening: Task<Void, Never>?
    private var settling: Task<Void, Never>?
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
        let bounds = window.convertToScreen(button.convert(button.bounds, to: nil))
        return overlay.isVisible ? bounds.union(overlay.frame) : bounds
    }

    /// Where the icon itself is, without anything unfolded.
    var iconFrame: NSRect { overlay.isVisible ? overlay.iconFrame : frame }

    /// Exactly where the button draws its image, on screen.
    private var imageFrame: NSRect? {
        guard let button = item.button, let window = button.window, let cell = button.cell as? NSButtonCell else { return nil }
        return window.convertToScreen(button.convert(cell.imageRect(forBounds: button.bounds), to: nil))
    }

    func setPanelOpen(_ isOpen: Bool) {
        isPanelOpen = isOpen
        if isOpen { finishMoments() }
        // AppKit clears the highlight when the mouse goes up, so set it after that.
        // Unfolded, one highlight across every reading would say nothing.
        DispatchQueue.main.async { self.item.button?.highlight(self.isPanelOpen && !self.state.isUnfolded) }
    }

    @objc private func clicked() {
        var click = Click(page: nil, isRight: NSApp.currentEvent?.type == .rightMouseDown, frame: iconFrame)
        if let shown, state.isUnfolded {
            let start = overlay.iconFrame.minX - shown.labelsWidth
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
        guard !settings.choices.silenced.contains(moment.kind), !isPanelOpen, !state.isUnfolded, isOnScreen else { return }
        if state.moments.add(moment) { startMomentTimer() }
    }

    /// False while a full screen app or a sleeping display hides the menu bar.
    private var isOnScreen: Bool { item.button?.window?.occlusionState.contains(.visible) ?? false }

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
            try? await Task.sleep(for: .milliseconds(80))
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
        var labels: [MenuBarDrawing.Label] = []
        if state.isUnfolded {
            let all = settings.choices.unfold.filter(store.available.contains).map { id in
                MenuBarDrawing.Label(id: id, icon: id.icon, tint: id.tint, text: store.reading(id).valueText)
            }
            // Decide what fits once, so readings do not come and go while the pointer is on them.
            let kept = shown?.labels.filter { $0.id != nil } ?? []
            labels = kept.isEmpty ? Self.fitting(all, room: room) : kept.compactMap { old in
                guard var label = all.first(where: { $0.id == old.id }) else { return nil }
                label.minWidth = MenuBarDrawing.width(of: old)
                return label
            }
        } else if let moment = state.moments.current {
            labels = Self.fitting([MenuBarDrawing.Label(id: nil, icon: moment.icon, tint: moment.tint, text: moment.text)], room: room)
        }
        next.labels = labels
        button.setAccessibilityLabel("Brewbar. " + readings.map(\.spokenText).joined(separator: ", "))
        guard next != shown else { return }
        shown = next
        if !labels.isEmpty { unfold(to: next) } else if overlay.isVisible { fold(to: next) } else { button.image = next.image() }
    }

    private func unfold(to drawing: MenuBarDrawing) {
        settling?.cancel()
        settling = nil
        // Still making room. What is shown by then is used.
        guard opening == nil else { return }
        if overlay.isVisible, drawing.width <= spacer { return overlay.update(drawing) }
        if !overlay.isVisible {
            guard let imageFrame, let window = item.button?.window else { return }
            overlay.show(drawing.folded, icon: imageFrame, scale: window.backingScaleFactor)
        }
        opening = Task {
            // Each step waits until the one before is on screen: first both icons, then the room, then the readings.
            try? await Task.sleep(for: .milliseconds(40))
            guard !Task.isCancelled, let shown else { return }
            // Only ever wider while open, so the other apps' icons move once.
            spacer = max(spacer, shown.width)
            setSpacer()
            try? await Task.sleep(for: .milliseconds(60))
            guard !Task.isCancelled else { return }
            opening = nil
            if let shown = self.shown { overlay.update(shown) }
        }
    }

    /// The readings slide back behind the icon, then the item gives its room back, then the real icon takes over.
    private func fold(to drawing: MenuBarDrawing) {
        opening?.cancel()
        opening = nil
        overlay.update(drawing)
        guard settling == nil else { return }
        settling = Task {
            try? await Task.sleep(for: .seconds(overlay.foldTime))
            guard !Task.isCancelled else { return }
            spacer = 0
            setSpacer()
            // macOS slides the item back in its own time.
            for _ in 0..<20 {
                try? await Task.sleep(for: .milliseconds(50))
                guard !Task.isCancelled else { return }
                if let now = imageFrame, abs(now.minX - overlay.iconFrame.minX) < 1 { break }
            }
            item.button?.image = shown?.image()
            // Both are drawn for a moment, so there is never a frame with no icon.
            try? await Task.sleep(for: .milliseconds(60))
            guard !Task.isCancelled else { return }
            overlay.hide()
            settling = nil
        }
    }

    private func setSpacer() {
        let size = NSSize(width: max(spacer, shown?.folded.width ?? 0), height: MenuBarDrawing.height)
        item.button?.image = NSImage(size: size, flipped: false) { _ in true }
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
