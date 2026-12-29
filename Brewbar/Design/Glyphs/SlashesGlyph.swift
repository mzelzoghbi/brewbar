import AppKit

/// The Slashes shape: three slanted bars, drawn in a 24 x 24 box with y pointing down, as in the design.
enum SlashesGlyph {
    static let box: CGFloat = 24
    static let lineWidth: CGFloat = 3.6

    /// Bar `index` (0 left, 1 middle, 2 right), from its bottom end to its top end.
    static func bar(_ index: Int) -> (bottom: CGPoint, top: CGPoint) {
        let shift = 6.6 * CGFloat(index)
        return (CGPoint(x: 3 + shift, y: 19.5), CGPoint(x: 7.8 + shift, y: 4.5))
    }

    /// A template image, so macOS tints it to suit the menu bar.
    static func templateImage(size: CGFloat) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: true) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.scaleBy(x: rect.width / box, y: rect.height / box)
            context.setLineWidth(lineWidth)
            context.setLineCap(.round)
            context.setStrokeColor(.black)
            for index in 0..<3 {
                let bar = bar(index)
                context.move(to: bar.bottom)
                context.addLine(to: bar.top)
            }
            context.strokePath()
            return true
        }
        image.isTemplate = true
        return image
    }
}
