import AppKit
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
