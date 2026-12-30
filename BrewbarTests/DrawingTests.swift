import AppKit
import SwiftUI
import Testing
@testable import Brewbar

@MainActor
struct DrawingTests {
    /// Renders at 4 pixels per unit and returns the opacity at a point in the 24 unit box.
    private func alpha(_ glyph: Glyph, _ x: CGFloat, _ y: CGFloat) -> CGFloat {
        let side = 96
        let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.translateBy(x: 0, y: CGFloat(side))
        context.scaleBy(x: 1, y: -1)
        glyph.draw(in: context, size: CGFloat(side))
        let pixels = context.data!.assumingMemoryBound(to: UInt8.self)
        return CGFloat(pixels[Int(y * 4) * side * 4 + Int(x * 4) * 4 + 3]) / 255
    }

    private func glyph(_ shape: IconShape, _ values: [Double?], palette: IconPalette = .automatic) -> Glyph {
        var style = IconStyle()
        style.shape = shape
        style.palette = palette
        let ids: [ReadingID] = [.battery, .processor, .memory]
        return Glyph(style: style, readings: zip(ids, values).map { Reading(id: $0, percent: $1, valueText: "") }, dark: false)
    }

    @Test func slashesFillFromTheBottom() {
        let half = glyph(.slashes, [50, 0, 100])
        #expect(alpha(half, 3.6, 17.6) > 0.95)
        #expect((0.15...0.35).contains(alpha(half, 7.2, 6.4)))
        #expect((0.15...0.35).contains(alpha(half, 10.2, 17.6)))
        #expect(alpha(half, 20.4, 6.4) > 0.95)
    }

    @Test func archesAndHaloFillFromTheLeft() {
        #expect(alpha(glyph(.arches, [50, 0, 0]), 2.3, 15) > 0.95)
        #expect(alpha(glyph(.arches, [50, 0, 0]), 21.7, 15) < 0.4)
        #expect(alpha(glyph(.halo, [50, 0, 0]), 2.6, 11) > 0.95)
        #expect(alpha(glyph(.halo, [50, 0, 0]), 21.4, 11) < 0.4)
        #expect(alpha(glyph(.halo, [100, 0, 0]), 12, 20.4) < 0.1)
    }

    @Test func monoBuddyCutsItsFaceOut() {
        #expect(alpha(glyph(.buddy, [100, 50, 0], palette: .mono), 8.3, 10) < 0.1)
        #expect(alpha(glyph(.buddy, [100, 50, 0], palette: .mono), 12, 5) > 0.95)
        #expect(glyph(.buddy, [1, 1, 1], palette: .mono).image(size: 20).isTemplate)
        #expect(!glyph(.buddy, [1, 1, 1]).image(size: 20).isTemplate)
    }

    @Test func everyShapeStaysInItsBox() {
        for shape in IconShape.allCases {
            for weight in IconWeight.allCases {
                var icon = glyph(shape, [100, 100, 100])
                icon.style.weight = weight
                for step in stride(from: 0.0, to: 24, by: 0.5) {
                    #expect(alpha(icon, step, 0) < 0.6 && alpha(icon, step, 23.75) < 0.6)
                }
            }
        }
    }

    @Test func lineIconsMatchTheirBox() {
        for icon in LineIcon.allCases {
            let box = SVGPath.parse(icon.rawValue).boundingBoxOfPath
            #expect(!box.isEmpty && CGRect(x: 0, y: 0, width: 24, height: 24).contains(box), "\(icon)")
        }
        // The battery's body: 18 wide with rounded corners, not a shape with inside out corners.
        #expect(SVGPath.parse(LineIcon.battery.rawValue).boundingBoxOfPath.minX == 1)
    }

    /// Writes the real screens as pictures when SNAPSHOT_DIR is set, to compare with the design.
    @Test func snapshots() throws {
        guard let folder = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        let store = ReadingStore()
        store.hasBattery = true
        store.battery = BatteryInfo(percent: 82, power: .battery, minutes: 312, watts: 9.4, cycles: 187, designCycles: 1000)
        store.batteryHealth = BatteryHealth(maximumCapacity: "94%", condition: "Normal")
        let gigabyte = 1_073_741_824.0
        store.memory = MemoryInfo(total: UInt64(18 * gigabyte), apps: UInt64(5.8 * gigabyte), wired: UInt64(2.6 * gigabyte),
                                  compressed: UInt64(2.6 * gigabyte), cached: UInt64(3.9 * gigabyte), swap: UInt64(0.4 * gigabyte), pressure: .low)
        for step in 0..<40 {
            store.addProcessor(ProcessorInfo(percent: step == 39 ? 16 : 18 + sin(Double(step) / 4) * 9 + Double(step * 11 % 7),
                                             load: [2.14, 1.96, 1.72], uptime: 533_000, cores: 10, heat: .cool))
        }
        store.volumes = [VolumeInfo(id: "/", name: "Macintosh HD", total: 494_000_000_000, free: 158_000_000_000),
                         VolumeInfo(id: "/Volumes/A", name: "Archive SSD", total: 2_000_000_000_000, free: 1_200_000_000_000)]
        let settings = SettingsStore(defaults: try #require(UserDefaults(suiteName: "BrewbarTests.snapshots")))
        settings.icon = IconStyle()

        func save(_ view: some View, _ name: String, dark: Bool) throws {
            let sky = dark ? Color(red: 0.16, green: 0.2, blue: 0.28) : Color(red: 0.75, green: 0.86, blue: 0.9)
            let host = NSHostingView(rootView: view.padding(20).background(sky).environment(\.colorScheme, dark ? .dark : .light))
            host.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            host.frame.size = host.fittingSize
            let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.8))
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])?.write(to: URL(filePath: "\(folder)/\(name)\(dark ? "-dark" : "").png"))
        }
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        for dark in [false, true] {
            for page in [ReadingID?.none] + ReadingID.allCases {
                let model = PanelModel()
                model.page = page
                try save(PanelView(store: store, settings: settings, model: model).background(.token(.glass), in: shape),
                         "panel-\(page?.rawValue ?? "home")", dark: dark)
            }
            for tab in SettingsTab.allCases {
                try save(SettingsView(store: store, settings: settings, tab: tab).frame(width: 780, height: 560),
                         "settings-\(tab.rawValue)", dark: dark)
            }
        }
    }
}
