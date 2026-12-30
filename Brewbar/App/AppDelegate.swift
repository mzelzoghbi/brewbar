import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = ReadingStore()
    let settings = SettingsStore()
    private(set) var statusItem: StatusItemController!
    private(set) var panel: PanelController!
    private(set) var settingsWindow: SettingsWindowController!
    private var sampler: Sampler!
    private var openSurfaces = Set<String>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = makeMainMenu()
        sampler = Sampler(store: store)
        sampler.start()

        settingsWindow = SettingsWindowController(store: store, settings: settings)
        settingsWindow.onVisibilityChange = { [weak self] in self?.setSurface("settings", open: $0) }

        panel = PanelController(store: store, settings: settings) { [weak self] in self?.settingsWindow.show() }
        panel.onVisibilityChange = { [weak self] isOpen in
            self?.setSurface("panel", open: isOpen)
            self?.statusItem.setHighlighted(isOpen)
        }

        statusItem = StatusItemController(store: store, settings: settings)
        statusItem.onClick = { [weak self] isRight in
            guard let self else { return }
            let frame = statusItem.frame, screen = statusItem.item.button?.window?.screen
            // A right click always lands on home, a left click also closes.
            if isRight { panel.open(under: frame, on: screen) } else { panel.toggle(under: frame, on: screen) }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        sampler?.stop()
    }

    /// Opening the app again, from Finder or Spotlight, shows the panel. It has no Dock icon to click.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        panel.open(under: statusItem.frame, on: statusItem.item.button?.window?.screen)
        return false
    }

    private func setSurface(_ name: String, open: Bool) {
        if open { openSurfaces.insert(name) } else { openSurfaces.remove(name) }
        sampler.isActive = !openSurfaces.isEmpty
        if name == "panel", open { sampler.readBatteryHealth() }
    }

    @objc private func showSettings() {
        panel.close()
        settingsWindow.show()
    }

    /// Never visible, but it makes the usual shortcuts work while a Brewbar window is in front.
    private func makeMainMenu() -> NSMenu {
        let app = NSMenu()
        app.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",").target = self
        app.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        app.addItem(withTitle: "Quit Brewbar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let main = NSMenu()
        let item = NSMenuItem()
        item.submenu = app
        main.addItem(item)
        return main
    }
}
