// Moves the real pointer, clicks and takes pictures of the real screen. For the screen test on GitHub's Macs.
// Usage: drive <folder>. Needs a running Brewbar.
import AppKit

let folder = CommandLine.arguments[1]
func post(_ type: CGEventType, _ point: CGPoint) {
    CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)
}
func wait(_ seconds: Double) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }
func move(_ point: CGPoint) { post(.mouseMoved, point); wait(0.05) }
func click(_ point: CGPoint) { move(point); post(.leftMouseDown, point); wait(0.05); post(.leftMouseUp, point) }
func shot(_ name: String) {
    let task = Process()
    task.executableURL = URL(filePath: "/usr/sbin/screencapture")
    task.arguments = ["-x"] + (1...NSScreen.screens.count).map { "\(folder)/\(name)-\($0).png" }
    try? task.run(); task.waitUntilExit()
}
/// Records the screen as a film while `body` runs.
func film(_ name: String, seconds: Int, _ body: () -> Void) {
    let task = Process()
    task.executableURL = URL(filePath: "/usr/sbin/screencapture")
    task.arguments = ["-x", "-v", "-V", "\(seconds)", "\(folder)/\(name).mov"]
    try? task.run(); wait(1.5); body(); task.waitUntilExit()
}
/// Brewbar's windows, front to back, in points from the top left of the screen.
func windows() -> [(layer: Int, frame: CGRect, owner: String)] {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    return list.compactMap { info in
        guard let bounds = info[kCGWindowBounds as String] as? NSDictionary, let frame = CGRect(dictionaryRepresentation: bounds) else { return nil }
        return (info[kCGWindowLayer as String] as? Int ?? 0, frame, info[kCGWindowOwnerName as String] as? String ?? "")
    }
}
func report(_ name: String) {
    print("== \(name)")
    for window in windows() where window.owner == "Brewbar" || (window.layer == 25 && window.frame.width < 600) { print("  ", window.owner, window.layer, window.frame) }
}
/// The menu bar icon through accessibility, because macOS draws it from another process.
func icon() -> CGRect? {
    guard let app = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == "com.zaplatform.brewbar" }) else { return nil }
    let element = AXUIElementCreateApplication(app.processIdentifier)
    var bar: CFTypeRef?, children: CFTypeRef?, position: CFTypeRef?, size: CFTypeRef?
    AXUIElementCopyAttributeValue(element, "AXExtrasMenuBar" as CFString, &bar)
    guard let bar else { return nil }
    AXUIElementCopyAttributeValue(bar as! AXUIElement, kAXChildrenAttribute as CFString, &children)
    guard let item = (children as? [AXUIElement])?.first else { return nil }
    AXUIElementCopyAttributeValue(item, kAXPositionAttribute as CFString, &position)
    AXUIElementCopyAttributeValue(item, kAXSizeAttribute as CFString, &size)
    var origin = CGPoint.zero, extent = CGSize.zero
    if let position { AXValueGetValue(position as! AXValue, .cgPoint, &origin) }
    if let size { AXValueGetValue(size as! AXValue, .cgSize, &extent) }
    return extent.width > 0 ? CGRect(origin: origin, size: extent) : nil
}

for screen in NSScreen.screens { print("screen", screen.frame, "scale", screen.backingScaleFactor, "main", screen == NSScreen.main) }
print("trusted", AXIsProcessTrusted(), "reduce motion", NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
/// The panel is Brewbar's 372 point wide window.
func panel() -> CGRect? { windows().first { $0.owner == "Brewbar" && $0.frame.width == 372 }?.frame }

let height = NSScreen.screens[0].frame.height
for (n, screen) in NSScreen.screens.enumerated() {
    // Counted from the top left of the first screen, like the pointer.
    let top = height - screen.frame.maxY, left = screen.frame.minX, away = CGPoint(x: left + 300, y: top + 500)
    // A click makes this display's menu bar the active one.
    click(away); wait(1.5)
    shot("\(n)-0-rest"); report("rest \(n)")
    guard var rest = icon() ?? windows().first(where: { $0.owner == "Brewbar" && $0.layer == 25 })?.frame else { print("No icon found"); continue }
    print("icon", rest)
    // Accessibility may answer for the other display. The distance from the right edge is the same on both.
    if !screen.frame.insetBy(dx: -1, dy: 0).contains(CGPoint(x: rest.midX, y: height - rest.midY)),
       let other = NSScreen.screens.first(where: { $0.frame.contains(CGPoint(x: rest.midX, y: height - rest.midY)) }) {
        rest.origin.x += screen.frame.maxX - other.frame.maxX
        rest.origin.y = top + 3
        print("moved to", rest)
    }
    let target = CGPoint(x: rest.midX, y: rest.midY)
    if n == 0 {
        film("1-unfold", seconds: 9) {
            move(target); wait(2); report("unfolded"); print("icon", icon() as Any)
            move(away); wait(2)
            move(target); wait(1.5)
            move(away); wait(1)
        }
    }
    move(target); wait(1.5); shot("\(n)-2-unfolded"); report("unfolded")
    click(target); wait(1.2); shot("\(n)-3-home"); report("home")
    guard let frame = panel() else { print("NO PANEL"); continue }
    for row in [2, 0] {
        click(CGPoint(x: frame.midX, y: frame.minY + 14 + 43 * CGFloat(row) + 20)); wait(1); shot("\(n)-4-page-\(row)"); report("page \(row)")
        if let page = panel() { click(CGPoint(x: page.minX + 30, y: page.minY + 30)); wait(1); shot("\(n)-5-back-\(row)") }
    }
    click(away); wait(1.5); shot("\(n)-6-closed"); report("closed")
}
