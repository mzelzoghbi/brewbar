import AppKit
import SwiftUI
import Testing
@testable import Brewbar

@MainActor
struct AppShellTests {
    @Test func runsAsAMenuBarApp() {
        #expect(Bundle.main.bundleIdentifier == "com.zaplatform.brewbar")
        #expect(Bundle.main.object(forInfoDictionaryKey: "LSUIElement") as? Bool == true)
        #expect(AppInfo.version == "1.0.0")
    }

    @Test func iconSpeaksItsReadings() throws {
        let delegate = try #require(NSApp.delegate as? AppDelegate)
        let button = try #require(delegate.statusItem.item.button)
        #expect(button.image != nil)
        #expect(button.accessibilityLabel()?.contains(ReadingID.memory.title) == true)
    }

    private func settle() async throws { try await Task.sleep(for: .milliseconds(350)) }

    /// Opens every real window once, with the real readings of this Mac.
    @Test func everyWindowOpensAndCloses() async throws {
        let name = "BrewbarTests.windows", defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        let settings = SettingsStore(defaults: defaults), page = StudioTests.samplePage()
        let claude = ClaudeStatus(link: ClaudeLink(settingsFile: URL(filePath: "/tmp/brewbar-none/settings.json"), folder: URL(filePath: "/tmp/brewbar-none")))
        let store = ReadingStore(claude: claude), sampler = Sampler(store: store, settings: settings)
        let before = Set(NSApp.windows.map(ObjectIdentifier.init))
        let panel = PanelController(store: store, settings: settings, location: LocationAccess(), sampler: sampler, openSettings: { _ in }, capture: { _ in })
        sampler.start()
        try await settle()
        #expect(store.memory != nil && store.prayer != nil && !store.volumes.isEmpty)

        panel.open(under: NSRect(x: 600, y: 868, width: 32, height: 24), on: NSScreen.main)
        try await settle()
        let opened = NSApp.windows.first { !before.contains(ObjectIdentifier($0)) && $0.isVisible }
        #expect((opened?.frame.height ?? 0) > 300)
        panel.close()
        try await settle()
        #expect(opened?.isVisible == false)

        let windows = SettingsWindowController(store: store, settings: settings)
        for tab in SettingsTab.allCases { windows.show(tab) }
        try await settle()
        let studio = StudioWindowController(settings: settings)
        studio.open(page, isCapture: true)
        try await settle()
        studio.open(page, isCapture: false)

        let screen = try #require(NSScreen.main), id = CGMainDisplayID()
        var ended = false
        for mode in CaptureMode.allCases {
            let overlay = CaptureOverlay(mode: mode, displays: [FrozenDisplay(id: id, screen: screen, image: page)], windows: []) { _ in ended = true }
            overlay.show()
            try await settle()
            let window = try #require(NSApp.windows.first { $0.level == .screenSaver && $0.isVisible })
            let escape = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
                                                       context: nil, characters: "\u{1B}", charactersIgnoringModifiers: "\u{1B}", isARepeat: false, keyCode: 53))
            window.sendEvent(escape)
            #expect(ended && !window.isVisible)
            ended = false
        }
        let thumbnail = Thumbnail(image: page, settings: settings, open: {})
        thumbnail.show()
        try await settle()
        thumbnail.close()
        for window in NSApp.windows where !before.contains(ObjectIdentifier(window)) { window.close() }
    }

    /// The panel must be exactly as tall as what is in it, with the first row at the top, whatever happens around it.
    @Test func panelAlwaysFitsItsContent() async throws {
        let name = "BrewbarTests.panel", defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        let settings = SettingsStore(defaults: defaults)
        let claude = ClaudeStatus(link: ClaudeLink(settingsFile: URL(filePath: "/tmp/brewbar-none/settings.json"), folder: URL(filePath: "/tmp/brewbar-none")))
        let store = ReadingStore(claude: claude), sampler = Sampler(store: store, settings: settings)
        sampler.start()
        sampler.stop()
        let before = Set(NSApp.windows.map(ObjectIdentifier.init))
        let panel = PanelController(store: store, settings: settings, location: LocationAccess(), sampler: sampler, openSettings: { _ in }, capture: { _ in })
        let window = try #require(NSApp.windows.first { !before.contains(ObjectIdentifier($0)) })
        let screen = try #require(NSScreen.main), anchor = NSRect(x: 700, y: screen.visibleFrame.maxY, width: 32, height: 24)

        func check(_ name: String) async throws {
            try await Task.sleep(for: .milliseconds(450))
            let content = NSHostingView(rootView: PanelView(store: store, settings: settings, model: panel.model, location: LocationAccess(), sampler: sampler))
            #expect(abs(window.frame.height - content.fittingSize.height) < 1, "\(name)")
            #expect(abs(window.frame.maxY - (screen.visibleFrame.maxY - PanelController.gap)) < 1, "\(name)")
            func check(_ view: NSView) {
                for child in view.subviews { #expect(child.frame == view.bounds, "\(name) \(type(of: child))") }
            }
            check(try #require(window.contentView))
        }
        for delay in [0, 40, 150, 290] {
            store.hasBattery = true
            panel.open(under: anchor, on: screen)
            try await Task.sleep(for: .milliseconds(delay))
            store.hasBattery = false
            try await check("a row goes after \(delay)")
            panel.model.page = .wifi
            try await check("page")
            panel.close()
            store.hasBattery = true
            panel.open(under: anchor, on: screen)
            try await check("a row comes back while closed")
            settings.choices.usesGlass.toggle()
            settings.choices.language = settings.language == .english ? .arabic : .english
            try await check("glass and language")
            panel.close()
        }
        settings.choices.language = .english
        window.close()
    }

    /// The icon keeps its place while readings unfold beside it, and gets the clicks meant for it.
    @Test func iconStaysWhileUnfolding() async throws {
        let icon = Glyph(style: IconStyle(), readings: [ReadingID.battery, .processor, .memory].map { Reading(id: $0, percent: 50, valueText: "") }, dark: false)
        var drawing = MenuBarDrawing(glyph: icon, glyphHeight: 18.5)
        let overlay = UnfoldOverlay(), place = NSRect(x: 600, y: 500, width: drawing.width, height: 22)
        drawing.labels = [ReadingID.network, .sound].map { .init(id: $0, icon: $0.icon, tint: $0.tint, text: "82%") }
        overlay.show(drawing, icon: place, scale: 2)
        #expect(overlay.iconFrame == place && overlay.frame.maxX == place.maxX && overlay.frame.width == drawing.width)
        try await settle()
        drawing.labels[1].text = "100%"
        overlay.update(drawing)
        #expect(overlay.iconFrame == place && overlay.frame.maxX == place.maxX)
        overlay.update(drawing.folded)
        #expect(overlay.iconFrame == place)
        overlay.hide()
        #expect(!overlay.isVisible)
    }

    @Test func panelStaysOnScreenAndUnderTheIcon() {
        let visible = NSRect(x: 0, y: 0, width: 1440, height: 868)
        let size = NSSize(width: 372, height: 260)
        func frame(iconAt x: CGFloat) -> NSRect {
            PanelController.frame(size: size, anchor: NSRect(x: x, y: 868, width: 32, height: 32), visible: visible)
        }
        #expect(frame(iconAt: 1400).maxX == 1428)
        #expect(frame(iconAt: 2).minX == 12)
        #expect(frame(iconAt: 700).midX == 716)
        #expect(frame(iconAt: 700).maxY == 860)
    }
}
