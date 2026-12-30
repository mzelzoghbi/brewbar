import AppKit
import SwiftUI

/// The glass panel under the icon. One window for the life of the app.
@MainActor
final class PanelController: NSObject {
    private final class Window: NSPanel {
        var onEscape: () -> Void = {}
        override var canBecomeKey: Bool { true }
        override func cancelOperation(_ sender: Any?) { onEscape() }
    }

    static let radius: CGFloat = 22
    static let gap: CGFloat = 8
    static let edge: CGFloat = 12

    let model = PanelModel()
    var onVisibilityChange: (Bool) -> Void = { _ in }
    private(set) var isOpen = false

    private let window: Window
    private let backdrop: GlassBackdrop
    private var anchor = NSRect.zero
    private var visible = NSRect.zero
    private var height: CGFloat = 300
    private var clickMonitor: Any?
    /// The whole menu bar item. A click there is handled by the item, not as a click outside.
    var iconFrame: () -> NSRect = { .zero }

    init(store: ReadingStore, settings: SettingsStore, location: LocationAccess, sampler: Sampler, openSettings: @escaping (SettingsTab?) -> Void, capture: @escaping (CaptureMode) -> Void) {
        backdrop = GlassBackdrop(radius: Self.radius, settings: settings)
        window = Window(contentRect: NSRect(x: 0, y: 0, width: PanelView.width, height: 300),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        super.init()
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.level = .popUpMenu
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.animationBehavior = .none
        window.setAccessibilityLabel("Brewbar")
        window.onEscape = { [weak self] in self?.goBack() }

        let view = PanelView(store: store, settings: settings, model: model, location: location, sampler: sampler, openSettings: { [weak self] tab in
            self?.close()
            openSettings(tab)
        }, capture: { [weak self] mode in
            self?.close()
            capture(mode)
        }, onResize: { [weak self] in self?.fit(height: $0.height) })
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []
        backdrop.setContent(host)
        window.contentView = backdrop
    }

    /// Opens under `anchor`, or closes when that page is already open. Nil is home.
    func toggle(under anchor: NSRect, on screen: NSScreen?, page: ReadingID? = nil) {
        if isOpen, page == nil || page == model.page { close() } else { open(under: anchor, on: screen, page: page) }
    }

    func open(under anchor: NSRect, on screen: NSScreen?, page: ReadingID? = nil) {
        guard let screen = screen ?? NSScreen.main else { return }
        self.anchor = anchor
        visible = screen.visibleFrame
        model.page = page
        guard !isOpen else {
            window.setFrame(frame, display: true)
            return
        }
        isOpen = true
        onVisibilityChange(true)
        window.contentView?.layoutSubtreeIfNeeded()

        let end = frame
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        window.alphaValue = 0
        window.setFrame(still ? end : end.offsetBy(dx: 0, dy: 10), display: true)
        window.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = still ? 0.12 : 0.28
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.2, 1)
            window.animator().alphaValue = 1
            window.animator().setFrame(self.frame, display: true)
        } completionHandler: { [weak self] in
            // An interrupted animation must not leave the panel out of place.
            MainActor.assumeIsolated {
                guard let self, self.isOpen else { return }
                self.window.alphaValue = 1
                self.window.setFrame(self.frame, display: true)
            }
        }
        // Clicks in other apps. Mouse monitors need no permission.
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.iconFrame().contains(NSEvent.mouseLocation) else { return }
                self.close()
            }
        }
    }

    func close() {
        guard isOpen else { return }
        isOpen = false
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        clickMonitor = nil
        window.orderOut(nil)
        onVisibilityChange(false)
    }

    /// Escape: from a page to home, from home to closed.
    private func goBack() {
        if model.page != nil { model.page = nil } else { close() }
    }

    private func fit(height: CGFloat) {
        guard height > 0, height != self.height else { return }
        self.height = height
        if isOpen { window.setFrame(frame, display: true) }
    }

    private var frame: NSRect {
        Self.frame(size: NSSize(width: PanelView.width, height: height), anchor: anchor, visible: visible)
    }

    /// Centred under the icon, but never closer to a screen edge than the design allows.
    static func frame(size: NSSize, anchor: NSRect, visible: NSRect) -> NSRect {
        let x = min(max(anchor.midX - size.width / 2, visible.minX + edge), visible.maxX - edge - size.width)
        let top = min(anchor.minY, visible.maxY) - gap
        return NSRect(x: x.rounded(), y: (top - size.height).rounded(), width: size.width, height: size.height)
    }
}

/// Real glass on macOS 26 and later and a blurred material before that.
/// Plain colour when the user turns glass off, here or with Reduce Transparency.
@MainActor
final class GlassBackdrop: NSView {
    private let radius: CGFloat
    private let settings: SettingsStore
    private var content: NSView?

    init(radius: CGFloat, settings: SettingsStore) {
        self.radius = radius
        self.settings = settings
        super.init(frame: .zero)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(rebuild),
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("Not used") }

    func setContent(_ view: NSView) {
        content = view
        track()
    }

    /// Rebuilds now, and again when the glass switch changes.
    private func track() {
        withObservationTracking { _ = settings.choices.usesGlass } onChange: { [weak self] in
            Task { @MainActor in self?.track() }
        }
        rebuild()
    }

    @objc private func rebuild() {
        guard let content else { return }
        content.removeFromSuperview()
        subviews.forEach { $0.removeFromSuperview() }

        if !settings.choices.usesGlass || NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency {
            fill(self, with: SolidView(token: .solid, radius: radius))
            fill(self, with: content)
        } else if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            glass.cornerRadius = radius
            glass.contentView = content
            fill(self, with: glass)
        } else {
            let blur = NSVisualEffectView()
            blur.material = .popover
            blur.state = .active
            blur.maskImage = Self.mask(radius: radius)
            fill(self, with: blur)
            fill(self, with: content)
        }
    }

    private func fill(_ parent: NSView, with child: NSView) {
        child.frame = parent.bounds
        child.autoresizingMask = [.width, .height]
        parent.addSubview(child)
    }

    /// A stretchable rounded rectangle, so the window shadow follows the corners.
    private static func mask(radius: CGFloat) -> NSImage {
        let side = radius * 2 + 1
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }
}

private final class SolidView: NSView {
    private let token: Token
    private let radius: CGFloat

    init(token: Token, radius: CGFloat) {
        self.token = token
        self.radius = radius
        super.init(frame: .zero)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("Not used") }

    override func draw(_ dirtyRect: NSRect) {
        token.nsColor.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
    }
}
