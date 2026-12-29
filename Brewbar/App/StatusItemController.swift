import AppKit

/// Owns Brewbar's one menu bar icon.
@MainActor
final class StatusItemController: NSObject {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

    override init() {
        super.init()
        item.button?.image = SlashesGlyph.templateImage(size: 20)
        item.button?.setAccessibilityLabel("Brewbar")
        item.menu = makeMenu()
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        let version = NSMenuItem(title: AppInfo.versionText, action: nil, keyEquivalent: "")
        version.isEnabled = false
        menu.addItem(version)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Brewbar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        return menu
    }
}
