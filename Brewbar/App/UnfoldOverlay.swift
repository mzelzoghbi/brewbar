import AppKit

/// Draws the icon and what unfolds from it, in a see-through window over the menu bar.
/// The icon stays where it is. The labels slide out from behind it, to the left.
/// Clicks go through to the menu bar item below.
@MainActor
final class UnfoldOverlay {
    private let window: NSPanel
    private let clip = CALayer()
    private let edge = CAGradientLayer()
    private let labels = CALayer()
    private let icon = CALayer()
    private var drawing: MenuBarDrawing?
    private var scale: CGFloat = 2
    private var labelsWidth: CGFloat = 0

    private(set) var isVisible = false
    /// On screen.
    private(set) var iconFrame = NSRect.zero
    var frame: NSRect { NSRect(x: iconFrame.minX - labelsWidth, y: iconFrame.minY, width: iconFrame.width + labelsWidth, height: iconFrame.height) }

    private var isStill: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    private static let unfoldTime = 0.42
    var foldTime: Double { isStill ? 0.15 : 0.28 }

    init() {
        window = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.level = NSWindow.Level(NSWindow.Level.statusBar.rawValue + 1)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.animationBehavior = .none
        window.setAccessibilityElement(false)
        let root = NSView()
        root.layer = CALayer()
        root.wantsLayer = true
        window.contentView = root
        clip.masksToBounds = true
        clip.mask = edge
        labels.anchorPoint = .zero
        clip.addSublayer(labels)
        root.layer?.addSublayer(clip)
        root.layer?.addSublayer(icon)
        // Fades over the empty edge of the last label, so nothing is cut off hard beside the icon.
        edge.startPoint = CGPoint(x: 0, y: 0.5)
        edge.endPoint = CGPoint(x: 1, y: 0.5)
        edge.colors = [NSColor.black.cgColor, NSColor.black.cgColor, NSColor.clear.cgColor]
        // Only the slide moves by itself.
        let still: [String: any CAAction] = Dictionary(uniqueKeysWithValues: ["position", "bounds", "contents", "opacity", "locations", "transform"].map { ($0, NSNull()) })
        for layer in [clip, edge, labels, icon] { layer.actions = still }
    }

    func show(_ drawing: MenuBarDrawing, icon frame: NSRect, scale: CGFloat) {
        self.scale = scale
        iconFrame = frame
        self.drawing = nil
        labelsWidth = 0
        isVisible = true
        update(drawing)
        window.orderFrontRegardless()
    }

    /// New values are drawn in place. Different labels, or none, slide.
    func update(_ next: MenuBarDrawing) {
        let old = drawing
        drawing = next
        icon.contents = next.folded.image().layerContents(forContentsScale: scale)
        if next.labels.isEmpty {
            if old?.labels.isEmpty == false { slide(out: false) }
            layout()
            return
        }
        labelsWidth = next.labelsWidth
        labels.contents = next.labelsImage().layerContents(forContentsScale: scale)
        layout()
        if old?.labels.map(\.icon) != next.labels.map(\.icon) { slide(out: true) }
    }

    func hide() {
        window.orderOut(nil)
        labels.removeAllAnimations()
        labels.contents = nil
        drawing = nil
        labelsWidth = 0
        isVisible = false
    }

    private func layout() {
        guard let drawing else { return }
        let width = drawing.folded.width, height = MenuBarDrawing.height
        // The right end is the fixed end, also when the number beside the icon changes.
        let right = iconFrame.maxX
        window.setFrame(NSRect(x: right - width - labelsWidth, y: iconFrame.midY - height / 2, width: width + labelsWidth, height: height), display: true)
        clip.frame = CGRect(x: 0, y: 0, width: labelsWidth, height: height)
        edge.frame = clip.bounds
        edge.locations = [0, NSNumber(value: Double(max(0, 1 - 7 / max(1, labelsWidth)))), 1]
        labels.bounds = CGRect(x: 0, y: 0, width: labelsWidth, height: height)
        icon.frame = CGRect(x: labelsWidth, y: 0, width: width, height: height)
        for layer in [labels, icon] { layer.contentsScale = scale }
    }

    /// The window server runs this, so it stays smooth while the app is busy.
    private func slide(out: Bool) {
        // From where it is now, when the pointer comes back halfway.
        let current = labels.presentation(), isMoving = labels.animation(forKey: "slide") != nil
        let folded = isStill ? 0 : labelsWidth
        let from = isMoving ? current?.position.x ?? 0 : (out ? folded : 0), fromOpacity = isMoving ? current?.opacity ?? 1 : (out ? 0 : 1)
        labels.position = CGPoint(x: out ? 0 : folded, y: 0)
        labels.opacity = out ? 1 : 0
        let move = CABasicAnimation(keyPath: "position.x")
        move.fromValue = from
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = fromOpacity
        let group = CAAnimationGroup()
        group.animations = [move, fade]
        group.duration = out && !isStill ? Self.unfoldTime : foldTime
        // A soft start gives the icons of other apps time to move away.
        group.timingFunction = out ? CAMediaTimingFunction(controlPoints: 0.35, 0, 0.15, 1) : CAMediaTimingFunction(controlPoints: 0.4, 0, 0.6, 1)
        labels.add(group, forKey: "slide")
    }
}
