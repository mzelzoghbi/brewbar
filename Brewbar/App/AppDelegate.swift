import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = ReadingStore()
    let settings = SettingsStore()
    private(set) var statusItem: StatusItemController!
    private(set) var panel: PanelController!
    private(set) var settingsWindow: SettingsWindowController!
    private var sampler: Sampler!
    private var capture: CaptureController!
    private var studio: StudioWindowController!
    private var welcome: WelcomeWindow?
    private let shortcuts = ShortcutCenter()
    private var openSurfaces = Set<String>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = makeMainMenu()
        sampler = Sampler(store: store, settings: settings)
        sampler.start()

        let location = LocationAccess()
        settingsWindow = SettingsWindowController(store: store, settings: settings)
        settingsWindow.onVisibilityChange = { [weak self] in self?.setSurface("settings", open: $0) }

        panel = PanelController(store: store, settings: settings, location: location, sampler: sampler, openSettings: { [weak self] in
            self?.settingsWindow.show($0)
        }, capture: { [weak self] in self?.capture.start($0) })
        panel.onVisibilityChange = { [weak self] isOpen in
            self?.setSurface("panel", open: isOpen)
            self?.statusItem.setPanelOpen(isOpen)
        }

        statusItem = StatusItemController(store: store, settings: settings)
        statusItem.onClick = { [weak self] click in
            guard let self else { return }
            let screen = statusItem.item.button?.window?.screen
            // A right click always lands on home, a left click also closes.
            if click.isRight {
                panel.open(under: click.frame, on: screen)
            } else {
                panel.toggle(under: click.frame, on: screen, page: click.page)
            }
        }
        studio = StudioWindowController(settings: settings)
        capture = CaptureController(settings: settings)
        capture.openStudio = { [weak self] in self?.studio.open($0, isCapture: $1) }
        capture.say = { [weak self] in self?.statusItem.say($0) }
        shortcuts.onAction = { [weak self] in self?.perform($0) }
        trackShortcuts()

        panel.iconFrame = { [weak self] in self?.statusItem.frame ?? .zero }
        sampler.onMoment = { [weak self] in self?.statusItem.say($0) }

        if !settings.choices.hasSeenWelcome {
            welcome = WelcomeWindow(store: store, settings: settings) { [weak self] in
                guard let self, !settings.choices.hasSeenWelcome else { return }
                settings.choices.hasSeenWelcome = true
                // Ends the tour at the real icon.
                DispatchQueue.main.async { self.openPanel() }
            }
            welcome?.show()
        }
    }

    private func openPanel() { panel.open(under: statusItem.iconFrame, on: statusItem.item.button?.window?.screen) }

    private func perform(_ action: ShortcutAction) {
        switch action {
        case .open: panel.toggle(under: statusItem.iconFrame, on: statusItem.item.button?.window?.screen)
        case .area: panel.close(); capture.start(.area)
        case .window: panel.close(); capture.start(.window)
        case .screen: panel.close(); capture.start(.screen)
        }
    }

    /// Registers the shortcuts now, and again when they change.
    private func trackShortcuts() {
        withObservationTracking {
            shortcuts.register(settings.isRecordingShortcut ? [:] : settings.choices.shortcuts)
        } onChange: { [weak self] in
            Task { @MainActor in self?.trackShortcuts() }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        sampler?.stop()
    }

    /// Opening the app again, from Finder or Spotlight, shows the panel. It has no Dock icon to click.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        openPanel()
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
        app.addItem(withTitle: L("Settings") + "…", action: #selector(showSettings), keyEquivalent: ",").target = self
        app.addItem(withTitle: L("Close window"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        app.addItem(withTitle: L("Quit Brewbar"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let main = NSMenu()
        // Text fields get cut, copy and paste from here.
        let edit = NSMenu()
        edit.addItem(withTitle: L("Undo"), action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: L("Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: L("Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: L("Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: L("Select all"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        for menu in [app, edit] {
            let item = NSMenuItem()
            item.submenu = menu
            main.addItem(item)
        }
        return main
    }
}
