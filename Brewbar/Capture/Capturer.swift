import AppKit
import ScreenCaptureKit

/// One display, frozen at the moment of capture, so open menus stay in the picture.
struct FrozenDisplay: Identifiable {
    let id: CGDirectDisplayID
    let screen: NSScreen
    let image: CGImage

    /// Pixels in the picture for each point on screen.
    var scale: CGFloat { CGFloat(image.width) / screen.frame.width }
}

enum Capturer {
    static var isAllowed: Bool { CGPreflightScreenCaptureAccess() }

    /// Takes every display at once.
    @MainActor static func freeze() async throws -> (displays: [FrozenDisplay], windows: [SCWindow]) {
        let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        let own = content.applications.filter { $0.processID == getpid() }
        var displays: [FrozenDisplay] = []
        for screen in NSScreen.screens {
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
                  let display = content.displays.first(where: { $0.displayID == id }) else { continue }
            let filter = SCContentFilter(display: display, excludingApplications: own, exceptingWindows: [])
            if #available(macOS 14.2, *) { filter.includeMenuBar = true }
            displays.append(FrozenDisplay(id: id, screen: screen, image: try await image(filter)))
        }
        // Real windows only, front to back. Menus, the Dock and tiny helpers have other layers or sizes.
        let windows = content.windows.filter {
            $0.windowLayer == 0 && $0.frame.width >= 60 && $0.frame.height >= 60 && $0.owningApplication?.processID != getpid()
        }
        return (displays, windows)
    }

    /// The window alone, whole, even where others cover it.
    @MainActor static func capture(_ window: SCWindow) async throws -> CGImage {
        try await image(SCContentFilter(desktopIndependentWindow: window))
    }

    @MainActor private static func image(_ filter: SCContentFilter) async throws -> CGImage {
        let configuration = SCStreamConfiguration()
        configuration.width = Int(filter.contentRect.width * CGFloat(filter.pointPixelScale))
        configuration.height = Int(filter.contentRect.height * CGFloat(filter.pointPixelScale))
        configuration.showsCursor = false
        configuration.ignoreShadowsSingleWindow = true
        return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
    }

    /// Cuts a selection, in points from the top left of the display, out of the frozen picture.
    static func cut(_ image: CGImage, to selection: CGRect, scale: CGFloat) -> CGImage? {
        let pixels = CGRect(x: selection.minX * scale, y: selection.minY * scale, width: selection.width * scale, height: selection.height * scale)
            .integral.intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return pixels.width < 1 || pixels.height < 1 ? nil : image.cropping(to: pixels)
    }
}
