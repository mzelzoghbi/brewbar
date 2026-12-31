import AppKit

/// What the menu bar shows: the icon, and to its left either the unfolded readings or a moment.
/// The icon is always at the right end, where macOS keeps an item in place when its width changes.
struct MenuBarDrawing: Equatable {
    struct Label: Equatable {
        /// Nil for a moment.
        var id: ReadingID?
        var icon: LineIcon
        var tint: Token
        var text: String
        /// Keeps its place when the text gets shorter, so the others do not shake.
        var minWidth: CGFloat = 0
    }

    static let height: CGFloat = 22
    private static let padding: CGFloat = 7
    private static let iconSide: CGFloat = 16
    private static let gap: CGFloat = 5

    var glyph: Glyph
    var glyphHeight: CGFloat
    var number: String?
    /// Left of the icon, in order.
    var labels: [Label] = []

    private struct Layout {
        var labels: [(label: Label, x: CGFloat, width: CGFloat)] = []
        var glyphX: CGFloat = 0
        var numberX: CGFloat = 0
        var width: CGFloat = 0
    }

    private static func attributes(_ color: CGColor) -> [NSAttributedString.Key: Any] {
        [.font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold),
         .foregroundColor: NSColor(cgColor: color) ?? .labelColor]
    }

    private static func width(_ text: String) -> CGFloat {
        ceil((text as NSString).size(withAttributes: attributes(.black)).width)
    }

    static func width(of label: Label) -> CGFloat { max(label.minWidth, padding * 2 + iconSide + gap + width(label.text)) }

    private var layout: Layout {
        var result = Layout(), x: CGFloat = 0
        for label in labels {
            let width = Self.width(of: label)
            result.labels.append((label, x, width))
            x += width
        }
        // One point either side leaves room for the bold weight.
        x += 1
        result.glyphX = x
        x += ceil(glyph.fitted(height: glyphHeight).width) + 1
        if let number {
            result.numberX = x + Self.gap
            x = result.numberX + Self.width(number)
        }
        result.width = x
        return result
    }

    var width: CGFloat { layout.width }

    /// The part left of the icon.
    var labelsWidth: CGFloat { labels.reduce(0) { $0 + Self.width(of: $1) } }

    /// The icon alone.
    var folded: MenuBarDrawing {
        var copy = self
        copy.labels = []
        return copy
    }

    /// The labels alone.
    func labelsImage() -> NSImage {
        let layout = layout
        return NSImage(size: NSSize(width: max(1, labelsWidth), height: Self.height), flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            for item in layout.labels { draw(item.label, at: item.x, ink: Token.ink.cgColor(dark: glyph.dark), in: context) }
            return true
        }
    }

    /// The unfolded reading at a distance from the left edge, and where it sits.
    func reading(at x: CGFloat) -> (id: ReadingID, x: CGFloat, width: CGFloat)? {
        layout.labels.first { x >= $0.x && x < $0.x + $0.width }.flatMap { item in
            item.label.id.map { ($0, item.x, item.width) }
        }
    }

    func image() -> NSImage {
        let layout = layout
        let image = NSImage(size: NSSize(width: layout.width, height: Self.height), flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            let ink = Token.ink.cgColor(dark: glyph.dark)
            for item in layout.labels { draw(item.label, at: item.x, ink: ink, in: context) }
            glyph.draw(in: context, at: CGPoint(x: layout.glyphX, y: (Self.height - glyph.fitted(height: glyphHeight).height) / 2),
                       height: glyphHeight)
            if let number { draw(number, at: layout.numberX, ink: ink) }
            return true
        }
        // Mono is a template, so macOS tints it like any other menu bar icon. A template has no room for colour.
        image.isTemplate = glyph.style.palette == .mono && labels.isEmpty
        return image
    }

    private func draw(_ text: String, at x: CGFloat, ink: CGColor) {
        let attributes = Self.attributes(ink), height = (text as NSString).size(withAttributes: attributes).height
        (text as NSString).draw(at: CGPoint(x: x, y: ((Self.height - height) / 2).rounded()), withAttributes: attributes)
    }

    private func draw(_ label: Label, at x: CGFloat, ink: CGColor, in context: CGContext) {
        let scale = Self.iconSide / 24
        context.saveGState()
        context.translateBy(x: x + Self.padding, y: (Self.height - Self.iconSide) / 2)
        context.scaleBy(x: scale, y: scale)
        context.addPath(SVGPath.parse(label.icon.rawValue))
        context.setLineWidth(2)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.setStrokeColor(label.tint.cgColor(dark: glyph.dark))
        context.strokePath()
        context.restoreGState()
        draw(label.text, at: x + Self.padding + Self.iconSide + Self.gap, ink: ink)
    }
}
