import AppKit
import Testing
@testable import Brewbar

@MainActor
struct StudioTests {
    init() { Language.current = .english }

    /// A made up page with private details in it.
    static func samplePage() -> CGImage {
        let context = MarkPainter.context(1400, 860)!
        context.translateBy(x: 0, y: 860)
        context.scaleBy(x: 1, y: -1)
        context.setFillColor(.hex(0xFFFFFF))
        context.fill(CGRect(x: 0, y: 0, width: 1400, height: 860))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        func write(_ text: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat = 24) {
            (text as NSString).draw(at: CGPoint(x: x, y: y), withAttributes: [.font: NSFont.systemFont(ofSize: size), .foregroundColor: NSColor.black])
        }
        write("Customers", 60, 60, 40)
        write("Lina Farouk", 60, 190)
        write("lina.farouk@example.com", 530, 190)
        write("4242 4242 4242 4242", 880, 190)
        write("Paid on 2027-01-15, order 10482", 60, 300)
        write("+20 100 123 4567", 530, 300)
        write("key_sample_51Hq9xTn27VbLw03RkZp8", 60, 760)
        NSGraphicsContext.restoreGraphicsState()
        return context.makeImage()!
    }

    @Test(arguments: [
        ("write to lina@example.com today", ["lina@example.com"], [false]),
        ("card 4242 4242 4242 4242 ok", ["4242 4242 4242 4242"], [true]),
        ("4242424242424242", ["4242424242424242"], [true]),
        // A misread digit must not leave a card showing.
        ("5105 9921 3345 1180", ["5105 9921 3345 1180"], [true]),
        ("Password: hunter2!", ["hunter2!"], [true]),
        ("كلمة المرور: أحمد123", ["أحمد123"], [true]),
        ("sk_live_51Hq9xTn27VbLw03RkZp8", ["sk_live_51Hq9xTn27VbLw03RkZp8"], [true]),
        ("IBAN GB82 WEST 1234 5698 7654 32", ["GB82 WEST 1234 5698 7654 32"], [true]),
        ("call +20 100 123 4567 now", ["+20 100 123 4567"], [false]),
        ("01001234567", ["01001234567"], [false]),
        ("Paid on 2027-01-15, order 10482, $61,420.00", [], []),
        ("version 1.0.0 (3) at 13:05, 1280 x 800", [], []),
        ("https://example.com/some/long/path/without/secrets", [], []),
        ("internationalizationconfiguration", [], []),
    ]) func findsWhatIsPrivate(text: String, found: [String], secrets: [Bool]) {
        let matches = PrivateDetails.find(in: text)
        #expect(matches.map { String(text[$0.range]) } == found)
        #expect(matches.map(\.isSecret) == secrets)
    }

    @Test func readsAPictureAndCoversTheRightPlaces() async {
        let areas = await PrivateDetails.find(in: Self.samplePage())
        func covers(_ x: CGFloat, _ y: CGFloat, secret: Bool) -> Bool { areas.contains { $0.rect.contains(CGPoint(x: x, y: y)) && $0.isSecret == secret } }
        #expect(covers(540, 205, secret: false) && covers(780, 205, secret: false), "\(areas)")
        #expect(covers(890, 205, secret: true) && covers(1090, 205, secret: true), "\(areas)")
        #expect(covers(540, 315, secret: false))
        #expect(covers(80, 775, secret: true) && covers(420, 775, secret: true), "\(areas)")
        #expect(!areas.contains { $0.rect.contains(CGPoint(x: 100, y: 205)) || $0.rect.contains(CGPoint(x: 100, y: 315)) }, "\(areas)")
    }

    private func pixels(_ image: CGImage, _ rect: CGRect) -> [[UInt8]] {
        let context = MarkPainter.context(image.width, image.height)!
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let data = context.data!.assumingMemoryBound(to: UInt8.self), row = context.bytesPerRow
        return (Int(rect.minY)..<Int(rect.maxY)).flatMap { y in (Int(rect.minX)..<Int(rect.maxX)).map { x in (0..<3).map { data[y * row + x * 4 + $0] } } }
    }

    /// The hidden part of the export must not depend on what was there, except for the few averages of blur and pixels.
    @Test func solidLeavesNothingBehind() {
        let page = Self.samplePage(), area = CGRect(x: 870, y: 180, width: 280, height: 50)
        let mark = { (mode: HideMode, isSecret: Bool) in
            Mark(kind: .hide(mode, isSecret: isSecret), start: area.origin, end: CGPoint(x: area.maxX, y: area.maxY))
        }
        for painted in [MarkPainter.paint([mark(.solid, false)], on: page), MarkPainter.paint([mark(.blur, true)], on: page), MarkPainter.paint([mark(.pixels, true)], on: page)] {
            #expect(Set(pixels(painted, area)) == [[0x16, 0x18, 0x1C]])
        }
        #expect(Set(pixels(MarkPainter.paint([mark(.pixels, false)], on: page), area)).count <= 19 * 4)
        // Outside the area nothing changes.
        let outside = CGRect(x: 60, y: 60, width: 220, height: 50)
        #expect(pixels(MarkPainter.paint([mark(.blur, false)], on: page), outside) == pixels(page, outside))
    }

    @Test func exportedFilesCarryNoOtherData() throws {
        let png = try #require(PictureFile(image: Self.samplePage()).png)
        let source = try #require(CGImageSourceCreateWithData(png as CFData, nil))
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any])
        #expect(properties["{GPS}"] == nil && properties["{TIFF}"] == nil)
        #expect(!String(decoding: png, as: Unicode.ASCII.self).contains(NSUserName()))
    }

    private static let picture = CGSize(width: 1400, height: 860)

    @Test func layoutsKeepEverythingInside() {
        for text in TextLayout.allCases {
            for shape in PictureShape.allCases {
                for ratio in FrameRatio.allCases {
                    var look = StudioLook()
                    (look.layout, look.shape, look.ratio, look.title, look.subtitle) = (text, shape, ratio, "A headline", "And a line below it")
                    let layout = StudioLayout(look: look, picture: Self.picture) { _, title, subtitle, gap in title * 1.1 + subtitle * 1.4 + gap }
                    let frame = CGRect(origin: .zero, size: layout.size).insetBy(dx: -0.5, dy: -0.5), name = "\(text) \(shape) \(ratio)"
                    if let ratio = ratio.value { #expect(abs(layout.size.width / layout.size.height - ratio) < 0.001, "\(name)") }
                    // A poster is meant to run off the bottom edge.
                    if text != .poster { #expect(frame.contains(layout.picture), "\(name)") }
                    #expect((text == .picture) == (layout.text == nil))
                    if let words = layout.text {
                        #expect(frame.contains(words), "\(name)")
                        #expect(text == .over ? layout.picture.contains(words) : !layout.picture.insetBy(dx: 1, dy: 1).intersects(words), "\(name)")
                    }
                }
            }
        }
    }

    @Test func exportKeepsTheRealPixels() throws {
        let document = StudioDocument(image: Self.samplePage())
        let export = try #require(document.export())
        // 7 percent of space on both sides of a picture shown at its own size.
        #expect(abs(Double(export.width) - 1400 / 0.86) <= 1)
        let preview = try #require(document.preview(width: 500))
        #expect(abs(Double(preview.width) / Double(preview.height) - Double(export.width) / Double(export.height)) < 0.01)
    }

    @Test func pointsLandWhereYouClick() {
        let layout = StudioRenderer.layout(StudioLook(), picture: Self.picture)
        #expect(StudioRenderer.pixel(at: CGPoint(x: layout.picture.minX, y: layout.picture.minY), layout: layout, picture: Self.picture).equalTo(.zero)
            || abs(StudioRenderer.pixel(at: layout.picture.origin, layout: layout, picture: Self.picture).x) < 0.01)
        let middle = StudioRenderer.pixel(at: CGPoint(x: layout.picture.midX, y: layout.picture.midY), layout: layout, picture: Self.picture)
        #expect(abs(middle.x - 700) < 0.01 && abs(middle.y - 430) < 0.01)
    }

    @Test func undoAndSteps() {
        let document = StudioDocument(image: Self.samplePage())
        for _ in 0..<3 { document.add(Mark(kind: .step(document.nextStep), start: .zero, end: .zero)) }
        document.remove(document.marks[0])
        #expect(document.marks.map(\.kind) == [.step(1), .step(2)])
        document.undo()
        #expect(document.marks.count == 3 && document.canRedo)
        document.redo()
        document.add(Mark(kind: .hide(.blur, isSecret: true), start: .zero, end: CGPoint(x: 9, y: 9)))
        document.setHideMode(.pixels)
        #expect(document.marks.last?.kind == .hide(.pixels, isSecret: true) && !document.canRedo && document.hidden == 1)
    }

    @Test func selectionsBecomePixels() throws {
        let page = Self.samplePage()
        let part = try #require(Capturer.cut(page, to: CGRect(x: 10.2, y: 20, width: 100, height: 50), scale: 2))
        #expect(part.width >= 200 && part.width <= 202 && part.height == 100)
        #expect(Capturer.cut(page, to: CGRect(x: 5000, y: 0, width: 10, height: 10), scale: 1) == nil)
        let selection = CaptureSelection(mode: .area)
        selection.rect = CGRect(x: 0, y: 0, width: 50, height: 50)
        selection.nudge(-10, 10, resize: false, within: CGSize(width: 100, height: 100))
        #expect(selection.rect == CGRect(x: 0, y: 10, width: 50, height: 50))
        selection.nudge(200, 0, resize: true, within: CGSize(width: 100, height: 100))
        #expect(selection.rect?.width == 100)
    }
}
