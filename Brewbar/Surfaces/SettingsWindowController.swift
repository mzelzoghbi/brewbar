import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    var onVisibilityChange: (Bool) -> Void = { _ in }

    private let store: ReadingStore
    private let settings: SettingsStore
    private let model = SettingsModel()
    private var window: NSWindow?

    init(store: ReadingStore, settings: SettingsStore) {
        self.store = store
        self.settings = settings
    }

    func show(_ tab: SettingsTab? = nil) {
        if let tab { model.tab = tab }
        let window = window ?? makeWindow()
        self.window = window
        window.title = L("Settings")
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        onVisibilityChange(true)
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 780, height: 600),
                              styleMask: [.titled, .closable], backing: .buffered, defer: true)
        window.title = L("Settings")
        window.titlebarAppearsTransparent = true
        window.backgroundColor = Token.solid.nsColor
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: SettingsView(store: store, settings: settings, model: model))
        window.setContentSize(NSSize(width: 780, height: 560))
        window.delegate = self
        window.center()
        return window
    }

    func windowWillClose(_ notification: Notification) {
        onVisibilityChange(false)
    }
}
