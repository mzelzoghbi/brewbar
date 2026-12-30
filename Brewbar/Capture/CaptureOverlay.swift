import AppKit
import ScreenCaptureKit
import SwiftUI

/// What the user is choosing, shared by the overlays on every display.
@MainActor @Observable
final class CaptureSelection {
    var mode: CaptureMode
    /// The display with a selection, and the selection in points from its top left.
    var display: CGDirectDisplayID?
    var rect: CGRect?
    var window: SCWindow?

    init(mode: CaptureMode) { self.mode = mode }

    /// Moves the selection, or with Shift changes its size, and keeps it on the display.
    func nudge(_ dx: CGFloat, _ dy: CGFloat, resize: Bool, within size: CGSize) {
        guard var rect else { return }
        if resize {
            rect.size.width = min(max(4, rect.width + dx), size.width - rect.minX)
            rect.size.height = min(max(4, rect.height + dy), size.height - rect.minY)
        } else {
            rect.origin.x = min(max(0, rect.minX + dx), size.width - rect.width)
            rect.origin.y = min(max(0, rect.minY + dy), size.height - rect.height)
        }
        self.rect = rect
    }
}

/// The dimmed layer over each display while the user picks something.
@MainActor
final class CaptureOverlay {
    enum Result {
        case area(FrozenDisplay, CGRect)
        case window(SCWindow)
        case screen(FrozenDisplay)
        /// Start again after three seconds, for things that only show while you do something.
        case later(CaptureMode)
        case cancelled
    }

    private final class Window: NSPanel {
        var onKey: (NSEvent) -> Bool = { _ in false }
        override var canBecomeKey: Bool { true }
        override func keyDown(with event: NSEvent) { if !onKey(event) { super.keyDown(with: event) } }
    }

    private var windows: [Window] = []
    private let displays: [FrozenDisplay]
    private let selection: CaptureSelection
    private var finish: ((Result) -> Void)?

    init(mode: CaptureMode, displays: [FrozenDisplay], windows targets: [SCWindow], finish: @escaping (Result) -> Void) {
        self.displays = displays
        self.finish = finish
        selection = CaptureSelection(mode: mode)
        for display in displays {
            let window = Window(contentRect: display.screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            window.level = .screenSaver
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
            window.isReleasedWhenClosed = false
            window.hidesOnDeactivate = false
            window.animationBehavior = .none
            window.acceptsMouseMovedEvents = true
            window.onKey = { [weak self] in self?.key($0) ?? false }
            let host = FirstClickView(rootView: OverlayView(display: display, targets: targets, selection: selection) { [weak self] in self?.end($0) })
            host.sizingOptions = []
            window.contentView = host
            window.setFrame(display.screen.frame, display: true)
            windows.append(window)
        }
    }

    /// The first click on a display already draws, instead of only bringing its window forward.
    private final class FirstClickView<Content: View>: NSHostingView<Content> {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }
    }

    func show() {
        windows.forEach { $0.orderFrontRegardless() }
        let mouse = NSEvent.mouseLocation
        (windows.first { $0.frame.contains(mouse) } ?? windows.first)?.makeKeyAndOrderFront(nil)
    }

    private func end(_ result: Result) {
        guard let finish else { return }
        self.finish = nil
        windows.forEach { $0.orderOut(nil) }
        windows = []
        finish(result)
    }

    private func key(_ event: NSEvent) -> Bool {
        let step: CGFloat = event.modifierFlags.contains(.option) ? 10 : 1, resize = event.modifierFlags.contains(.shift)
        let display = displays.first { $0.id == selection.display }, size = display?.screen.frame.size ?? .zero
        switch event.keyCode {
        case 53: end(.cancelled)
        case 36, 76:
            if let display, let rect = selection.rect { end(.area(display, rect)) }
        case 123: selection.nudge(-step, 0, resize: resize, within: size)
        case 124: selection.nudge(step, 0, resize: resize, within: size)
        case 125: selection.nudge(0, step, resize: resize, within: size)
        case 126: selection.nudge(0, -step, resize: resize, within: size)
        default: return false
        }
        return true
    }
}

struct OverlayView: View {
    let display: FrozenDisplay
    let targets: [SCWindow]
    let selection: CaptureSelection
    let end: (CaptureOverlay.Result) -> Void
    @State private var start: CGPoint?

    private static let dim = Color(cgColor: .hex(0x080A10, alpha: 0.42))

    /// The bright part, in this display's own points.
    private var bright: CGRect? {
        switch selection.mode {
        case .area: selection.display == display.id ? selection.rect : nil
        case .window: selection.window.map(frame).flatMap { bounds.intersects($0) ? $0 : nil }
        case .screen: selection.display == display.id ? bounds : nil
        }
    }

    private var bounds: CGRect { CGRect(origin: .zero, size: display.screen.frame.size) }

    /// Window frames count from the top left of the main display.
    private func frame(of window: SCWindow) -> CGRect {
        let main = NSScreen.screens.first?.frame.maxY ?? 0
        return window.frame.offsetBy(dx: -display.screen.frame.minX, dy: -(main - display.screen.frame.maxY))
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Image(decorative: display.image, scale: display.scale).resizable()
            Path { path in
                path.addRect(bounds)
                if let bright { path.addRect(bright) }
            }
            .fill(Self.dim, style: FillStyle(eoFill: true))
            if let bright {
                Rectangle().stroke(.white, lineWidth: 1.5).frame(width: bright.width, height: bright.height).offset(x: bright.minX, y: bright.minY)
                if selection.mode == .area { size(of: bright) }
            }
            toolbar
        }
        .frame(width: bounds.width, height: bounds.height)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .local).onChanged(dragged).onEnded(released))
        .onContinuousHover { if case .active(let point) = $0 { hovered(point) } }
        .environment(\.layoutDirection, .leftToRight)
        .ignoresSafeArea()
    }

    private func size(of rect: CGRect) -> some View {
        let text = "\(Int((rect.width * display.scale).rounded())) × \(Int((rect.height * display.scale).rounded()))"
        // Under the selection, or inside it when there is no room.
        let y = rect.maxY + 32 < bounds.height ? rect.maxY + 8 : rect.maxY - 30
        return Text(text).bodyText().foregroundStyle(.white).padding(.horizontal, 7).padding(.vertical, 2)
            .background(.black, in: RoundedRectangle(cornerRadius: 6))
            .fixedSize()
            .frame(width: max(rect.width, 110), alignment: .trailing)
            .offset(x: rect.minX, y: y)
            .allowsHitTesting(false)
    }

    private var toolbar: some View {
        HStack(spacing: 4) {
            SegmentedChoice(label: L("Capture"), options: CaptureMode.allCases.map { ($0, $0.title) }, selection: Binding { selection.mode } set: {
                selection.mode = $0
                selection.rect = nil
                selection.window = nil
            })
            Button { end(.later(selection.mode)) } label: {
                HStack(spacing: 6) {
                    LineIconView(icon: .timer)
                    Text(L("3 seconds")).bodyText(.medium)
                }
                .padding(.horizontal, 12).frame(minHeight: 32)
            }
            .buttonStyle(BrewButtonStyle())
            TextButton(title: L("Cancel")) { end(.cancelled) }
        }
        .padding(6)
        .foregroundStyle(.token(.ink))
        .background(.token(.solid), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(color: .black.opacity(0.3), radius: 16, y: 6)
        .environment(\.layoutDirection, Language.current.isRightToLeft ? .rightToLeft : .leftToRight)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .padding(.bottom, 88)
        // Out of the way while drawing.
        .opacity(start == nil ? 1 : 0)
    }

    private func hovered(_ point: CGPoint) {
        guard start == nil else { return }
        switch selection.mode {
        case .area: break
        case .window:
            // The list is front to back, so the first match is the one you see.
            selection.window = targets.first { frame(of: $0).contains(point) }
        case .screen: selection.display = display.id
        }
    }

    private func dragged(_ drag: DragGesture.Value) {
        guard selection.mode == .area else { return }
        start = drag.startLocation
        selection.display = display.id
        selection.rect = CGRect(x: min(drag.startLocation.x, drag.location.x), y: min(drag.startLocation.y, drag.location.y),
                                width: abs(drag.location.x - drag.startLocation.x), height: abs(drag.location.y - drag.startLocation.y))
            .intersection(bounds)
    }

    private func released(_ drag: DragGesture.Value) {
        start = nil
        switch selection.mode {
        case .area:
            // A click without a drag is not a selection.
            if let rect = selection.rect, rect.width >= 6, rect.height >= 6 { end(.area(display, rect)) } else { selection.rect = nil }
        case .window:
            hovered(drag.location)
            if let window = selection.window { end(.window(window)) }
        case .screen: end(.screen(display))
        }
    }
}
