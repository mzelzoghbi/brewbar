import AppKit
import SwiftUI

/// Once, on the first launch. A menu bar app has no Dock icon, so people need to know where to look.
@MainActor
final class WelcomeWindow: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private let onDone: () -> Void

    init(store: ReadingStore, settings: SettingsStore, onDone: @escaping () -> Void) {
        self.onDone = onDone
        super.init()
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: true)
        window.title = "Brewbar"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.backgroundColor = Token.solid.nsColor
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: WelcomeView(store: store, settings: settings) { [weak window] in window?.close() })
        window.contentView = host
        window.setContentSize(host.fittingSize)
        window.delegate = self
        window.center()
        self.window = window
    }

    func show() {
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) { onDone() }
}

struct WelcomeView: View {
    let store: ReadingStore
    let settings: SettingsStore
    let done: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(L("Brewbar lives in your menu bar")).cardNumber()
                Text(L("Look at the top right of your screen. Point at the icon to unfold it, click it to open everything."))
                    .bodyText().foregroundStyle(.token(.dim)).fixedSize(horizontal: false, vertical: true)
            }
            ShapePicker(settings: settings, readings: store.slots(for: settings.icon).map(store.reading))
            Text(L("Pick a look. You can change it any time.")).bodyText().foregroundStyle(.token(.dim))
            RowGroup { LoginRow(isFirst: true) }
            Button(action: done) { Text(L("Show me")).bodyText(.medium).frame(maxWidth: .infinity, minHeight: 34) }
                .buttonStyle(BrewButtonStyle(kind: .selected)).keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 28).padding(.top, 40).padding(.bottom, 26)
        .frame(width: 520)
        .spoken(in: settings.language)
        .foregroundStyle(.token(.ink))
        .background(.token(.solid))
    }
}
