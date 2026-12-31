// Puts three plain icons in the menu bar, to see what happens to other apps' icons beside Brewbar.
import AppKit

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let items = ["moon.fill", "bolt.fill", "leaf.fill"].map { name in
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    item.button?.image = NSImage(systemSymbolName: name, accessibilityDescription: name)
    return item
}
app.run()
