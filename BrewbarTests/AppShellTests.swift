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

    @Test func showsOneTemplateIconWithAQuitCommand() throws {
        let delegate = try #require(NSApp.delegate as? AppDelegate)
        let item = try #require(delegate.statusItem?.item)
        #expect(item.isVisible)
        #expect(item.button?.image?.isTemplate == true)
        #expect(item.button?.image?.size == NSSize(width: 20, height: 20))
        #expect(item.menu?.items.last?.title == "Quit Brewbar")
    }

    @Test func slashesStayInsideTheirBox() {
        let radius = SlashesGlyph.lineWidth / 2
        for index in 0..<3 {
            let bar = SlashesGlyph.bar(index)
            for point in [bar.bottom, bar.top] {
                #expect(point.x - radius >= 0 && point.x + radius <= SlashesGlyph.box)
                #expect(point.y - radius >= 0 && point.y + radius <= SlashesGlyph.box)
            }
        }
    }
}
