import AppKit
import ScreenCaptureKit
import SwiftUI

/// Runs a capture from the first click to the small picture in the corner.
@MainActor
final class CaptureController {
    var openStudio: (CGImage, _ isCapture: Bool) -> Void = { _, _ in }
    /// Shows a short text beside the icon.
    var say: (Moment) -> Void = { _ in }

    private let settings: SettingsStore
    private var overlay: CaptureOverlay?
    private var thumbnail: Thumbnail?
    private var permission: PermissionWindow?
    private var isBusy = false

    init(settings: SettingsStore) { self.settings = settings }

    func start(_ mode: CaptureMode, delay: Bool = false) {
        guard !isBusy else { return }
        guard Capturer.isAllowed else {
            // The first call shows the system's question. Later calls do nothing, so explain what to do.
            CGRequestScreenCaptureAccess()
            permission = PermissionWindow(language: settings.language)
            permission?.show()
            return
        }
        isBusy = true
        thumbnail?.close()
        thumbnail = nil
        Task {
            if delay {
                for second in [3, 2, 1] {
                    say(Moment(kind: .capture, icon: .timer, tint: .gold, text: L("Capturing in %@", "\(second)")))
                    try? await Task.sleep(for: .seconds(1))
                }
            }
            // Lets the panel and the countdown leave the screen first.
            try? await Task.sleep(for: .milliseconds(180))
            await choose(mode)
        }
    }

    private func choose(_ mode: CaptureMode) async {
        do {
            let (displays, windows) = try await Capturer.freeze()
            guard !displays.isEmpty else { throw CancellationError() }
            if mode == .screen {
                let mouse = NSEvent.mouseLocation
                return done((displays.first { $0.screen.frame.contains(mouse) } ?? displays[0]).image)
            }
            overlay = CaptureOverlay(mode: mode, displays: displays, windows: windows) { [weak self] in self?.chosen($0) }
            overlay?.show()
        } catch { failed() }
    }

    private func chosen(_ result: CaptureOverlay.Result) {
        overlay = nil
        switch result {
        case .cancelled: isBusy = false
        case .later(let mode):
            isBusy = false
            start(mode, delay: true)
        case .area(let display, let rect):
            if let image = Capturer.cut(display.image, to: rect, scale: display.scale) { done(image) } else { isBusy = false }
        case .screen(let display): done(display.image)
        case .window(let window):
            Task { do { done(try await Capturer.capture(window)) } catch { failed() } }
        }
    }

    private func failed() {
        isBusy = false
        say(Moment(kind: .capture, icon: .area, tint: .red, text: L("That could not be captured")))
    }

    private func done(_ image: CGImage) {
        isBusy = false
        thumbnail = Thumbnail(image: image, settings: settings) { [weak self] in
            self?.thumbnail = nil
            self?.openStudio(image, true)
        }
        thumbnail?.show()
    }
}

/// The small picture at the bottom right after a capture. It can be dragged into other apps.
@MainActor
final class Thumbnail {
    private let window: NSPanel
    private var timer: Timer?

    init(image: CGImage, settings: SettingsStore, open: @escaping () -> Void) {
        window = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.becomesKeyOnlyIfNeeded = true
        let view = ThumbnailView(image: image, open: { [weak self] in
            self?.close()
            open()
        }, close: { [weak self] in self?.close() }, hover: { [weak self] in self?.wait(!$0) })
        .spoken(in: settings.language)
        let host = NSHostingView(rootView: view)
        window.contentView = host
        window.setContentSize(host.fittingSize)
    }

    func show() {
        let mouse = NSEvent.mouseLocation, screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        guard let area = screen?.visibleFrame else { return }
        window.setFrameOrigin(NSPoint(x: area.maxX - window.frame.width - 16, y: area.minY + 16))
        window.orderFrontRegardless()
        wait(true)
    }

    /// Goes away by itself, but not while the pointer is on it.
    private func wait(_ isWaiting: Bool) {
        timer?.invalidate()
        guard isWaiting else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 20, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.close() } }
    }

    func close() {
        timer?.invalidate()
        window.orderOut(nil)
    }
}

struct ThumbnailView: View {
    let image: CGImage
    let open: () -> Void
    let close: () -> Void
    var hover: (Bool) -> Void = { _ in }
    @State private var isCopied = false

    var body: some View {
        VStack(spacing: 8) {
            Image(decorative: image, scale: 1).resizable().aspectRatio(contentMode: .fill)
                .frame(width: 220, height: min(170, max(60, 220 * CGFloat(image.height) / CGFloat(image.width))))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .draggable(PictureFile(image: image))
                .accessibilityLabel(L("Your capture")).accessibilityAddTraits(.isImage)
            HStack(spacing: 6) {
                Button(action: open) { Text(L("Open Studio")).bodyText(.medium).lineLimit(1).minimumScaleFactor(0.8).padding(.horizontal, 8).frame(maxWidth: .infinity, minHeight: 32) }
                    .buttonStyle(BrewButtonStyle(kind: .selected))
                TextButton(title: isCopied ? L("Copied") : L("Copy")) {
                    PictureFile(image: image).copy()
                    isCopied = true
                }
                IconButton(icon: .remove, label: L("Close"), action: close)
            }
        }
        .frame(width: 220)
        .padding(8)
        .foregroundStyle(.token(.ink))
        .background(.token(.solid), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.token(.line), lineWidth: 0.5))
        .onHover(perform: hover)
    }
}

/// Explains the one permission capture needs. macOS often wants the app opened again afterwards.
@MainActor
final class PermissionWindow {
    private let window: NSWindow

    init(language: Language) {
        window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: true)
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.title = L("Screen Recording")
        window.backgroundColor = Token.solid.nsColor
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: PermissionView().spoken(in: language))
        window.contentView = host
        window.setContentSize(host.fittingSize)
        window.center()
    }

    func show() {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }
}

struct PermissionView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Capture needs Screen Recording")).cardNumber()
            Text(L("Turn Brewbar on under Screen Recording in System Settings, then open Brewbar again. Pictures stay on this Mac."))
                .bodyText().foregroundStyle(.token(.dim)).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                TextButton(title: L("Open System Settings"), isSelected: true) { SystemSettings.screenRecording.open() }
                TextButton(title: L("Quit and open again")) { AppInfo.relaunch() }
            }
        }
        .padding(.horizontal, 26).padding(.top, 38).padding(.bottom, 24)
        .frame(width: 440, alignment: .leading)
        .foregroundStyle(.token(.ink))
        .background(.token(.solid))
    }
}
