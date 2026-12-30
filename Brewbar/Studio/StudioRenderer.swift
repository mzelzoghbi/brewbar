import AppKit

/// Draws the finished frame. The preview and the export both come from here.
@MainActor
enum StudioRenderer {
    static func layout(_ look: StudioLook, picture: CGSize) -> StudioLayout {
        StudioLayout(look: look, picture: picture) { width, title, subtitle, gap in
            let lines = texts(look, title: title, subtitle: subtitle, centered: true, color: .black)
            let height = lines.reduce(0) { $0 + Self.height($1, width: width) }
            return height + (lines.count > 1 ? gap : 0)
        }
    }

    /// The width at which the picture keeps its own pixels, within reason.
    static func exportWidth(_ layout: StudioLayout, picture: CGSize) -> CGFloat {
        let scale = max(layout.picture.width / picture.width, layout.picture.height / picture.height)
        let width = StudioLayout.width / scale, longest = max(1, layout.size.height / layout.size.width) * width
        return (longest > 10000 ? width * 10000 / longest : width).rounded()
    }

    static func render(_ picture: CGImage, look: StudioLook, width: CGFloat) -> CGImage? {
        let source = CGSize(width: picture.width, height: picture.height), layout = layout(look, picture: source)
        let scale = width / StudioLayout.width
        guard let context = MarkPainter.context(max(1, Int(width.rounded())), max(1, Int((layout.size.height * scale).rounded()))) else { return nil }
        context.interpolationQuality = .high
        context.translateBy(x: 0, y: CGFloat(context.height))
        context.scaleBy(x: scale, y: -scale)

        backdrop(look.backdrop, picture: picture, size: layout.size, in: context)
        let shape = path(layout.picture, corners: layout.corners)
        if look.shadow > 0, look.backdrop != .none || look.space > 0 {
            context.saveGState()
            // Shadows ignore the scale of the context, so scale them by hand.
            context.setShadow(offset: CGSize(width: 0, height: -StudioLayout.width * 0.022 * scale), blur: StudioLayout.width * 0.055 * scale,
                              color: .hex(0x000000, alpha: look.shadow / 130))
            context.addPath(shape)
            context.setFillColor(.hex(0x000000))
            // Only the shadow: the picture may be transparent.
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            context.fillPath()
            context.endTransparencyLayer()
            context.restoreGState()
            context.saveGState()
            context.addPath(shape)
            context.clip()
            context.setBlendMode(.clear)
            context.fill(layout.picture)
            context.setBlendMode(.normal)
            backdrop(look.backdrop, picture: picture, size: layout.size, in: context)
            context.restoreGState()
        }

        context.saveGState()
        context.addPath(shape)
        context.clip()
        draw(picture, filling: layout.picture, in: context)
        if look.layout == .over, let text = layout.text { fade(under: text, picture: layout.picture, in: context) }
        context.restoreGState()

        if let text = layout.text { write(look, layout: layout, in: text, picture: picture, context: context) }
        return context.makeImage()
    }

    /// Turns a point in the frame into a pixel of the picture. Nil outside it.
    static func pixel(at point: CGPoint, layout: StudioLayout, picture: CGSize) -> CGPoint {
        let scale = max(layout.picture.width / picture.width, layout.picture.height / picture.height)
        return CGPoint(x: (point.x - layout.picture.midX) / scale + picture.width / 2, y: (point.y - layout.picture.midY) / scale + picture.height / 2)
    }

    // MARK: Parts

    private static func draw(_ image: CGImage, filling rect: CGRect, in context: CGContext) {
        let scale = max(rect.width / CGFloat(image.width), rect.height / CGFloat(image.height))
        let size = CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
        context.saveGState()
        context.translateBy(x: rect.midX - size.width / 2, y: rect.midY + size.height / 2)
        context.scaleBy(x: 1, y: -1)
        context.draw(image, in: CGRect(origin: .zero, size: size))
        context.restoreGState()
    }

    private static func path(_ rect: CGRect, corners: (top: CGFloat, bottom: CGFloat)) -> CGPath {
        let path = CGMutablePath(), top = min(corners.top, rect.width / 2, rect.height), bottom = min(corners.bottom, rect.width / 2, rect.height - top)
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + top))
        path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.minY), tangent2End: CGPoint(x: rect.midX, y: rect.minY), radius: top)
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.minY), tangent2End: CGPoint(x: rect.maxX, y: rect.minY + top), radius: top)
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY), tangent2End: CGPoint(x: rect.midX, y: rect.maxY), radius: bottom)
        path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: rect.minY + top), radius: bottom)
        path.closeSubpath()
        return path
    }

    /// The picture's average colour, darkened, so white text always reads on it.
    static func matchColor(_ picture: CGImage) -> CGColor {
        guard let context = MarkPainter.context(1, 1) else { return .hex(0x101114) }
        context.interpolationQuality = .medium
        context.draw(picture, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        guard let data = context.data?.assumingMemoryBound(to: UInt8.self) else { return .hex(0x101114) }
        func part(_ index: Int) -> CGFloat { CGFloat(data[index]) / 255 * 0.36 }
        return CGColor(srgbRed: part(0), green: part(1), blue: part(2), alpha: 1)
    }

    private static func backdrop(_ backdrop: Backdrop, picture: CGImage, size: CGSize, in context: CGContext) {
        let rect = CGRect(origin: .zero, size: size)
        if let colors = backdrop.colors,
           let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [CGColor.hex(colors.from), .hex(colors.to)] as CFArray, locations: [0, 1]) {
            // 160 degrees, corner to corner, as CSS counts it.
            let angle = 160 * CGFloat.pi / 180, length = abs(size.width * sin(angle)) + abs(size.height * cos(angle))
            let half = CGVector(dx: sin(angle) * length / 2, dy: -cos(angle) * length / 2)
            context.drawLinearGradient(gradient, start: CGPoint(x: rect.midX - half.dx, y: rect.midY - half.dy),
                                       end: CGPoint(x: rect.midX + half.dx, y: rect.midY + half.dy), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        } else if backdrop == .match {
            context.setFillColor(matchColor(picture))
            context.fill(rect)
        }
    }

    private static func fade(under text: CGRect, picture: CGRect, in context: CGContext) {
        guard let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                        colors: [CGColor.hex(0, alpha: 0), .hex(0, alpha: 0.82), .hex(0, alpha: 0.82)] as CFArray, locations: [0, 0.55, 1]) else { return }
        context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: text.minY - StudioLayout.width * 0.08), end: CGPoint(x: 0, y: picture.maxY), options: [])
    }

    // MARK: Text

    private static func font(_ typeface: Typeface, _ size: CGFloat, _ weight: NSFont.Weight) -> NSFont {
        let base = NSFont.systemFont(ofSize: size, weight: weight)
        let design: NSFontDescriptor.SystemDesign = switch typeface {
        case .sans: .default
        case .serif: .serif
        case .rounded: .rounded
        case .mono: .monospaced
        }
        return base.fontDescriptor.withDesign(design).flatMap { NSFont(descriptor: $0, size: size) } ?? base
    }

    private static func texts(_ look: StudioLook, title: CGFloat, subtitle: CGFloat, centered: Bool, color: NSColor) -> [NSAttributedString] {
        func make(_ text: String, _ size: CGFloat, _ weight: NSFont.Weight, _ line: CGFloat, _ color: NSColor, tight: Bool) -> NSAttributedString? {
            guard !text.isEmpty else { return nil }
            // Each text decides its own direction, so an Arabic headline aligns right.
            let isArabic = NSLinguisticTagger.dominantLanguage(for: text).map { ["ar", "fa", "ur", "he"].contains($0) } ?? false
            let style = NSMutableParagraphStyle()
            style.baseWritingDirection = isArabic ? .rightToLeft : .leftToRight
            style.alignment = centered ? .center : isArabic ? .right : .left
            style.lineHeightMultiple = isArabic ? 1 : line
            style.lineBreakStrategy = .pushOut
            var attributes: [NSAttributedString.Key: Any] = [.font: font(look.typeface, size, weight), .foregroundColor: color, .paragraphStyle: style]
            if tight, !isArabic { attributes[.kern] = -0.025 * size }
            return NSAttributedString(string: text, attributes: attributes)
        }
        return [make(look.title, title, .bold, 0.92, color, tight: true),
                make(look.subtitle, subtitle, .regular, 1.1, color.withAlphaComponent(0.8), tight: false)].compactMap { $0 }
    }

    private static func height(_ text: NSAttributedString, width: CGFloat) -> CGFloat {
        ceil(text.boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading]).height)
    }

    private static func write(_ look: StudioLook, layout: StudioLayout, in rect: CGRect, picture: CGImage, context: CGContext) {
        let color = look.layout == .over ? .hex(0xFFFFFF) : CGColor.hex(look.backdrop.colors?.text ?? (look.backdrop == .match ? 0xFFFFFF : 0x17181A))
        let centered = !(look.layout.isSide || look.layout == .over)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        var y = rect.minY
        for text in texts(look, title: layout.titleSize, subtitle: layout.subtitleSize, centered: centered, color: NSColor(cgColor: color) ?? .black) {
            let height = height(text, width: rect.width)
            text.draw(with: CGRect(x: rect.minX, y: y, width: rect.width, height: height), options: [.usesLineFragmentOrigin, .usesFontLeading])
            y += height + layout.textGap
        }
        NSGraphicsContext.restoreGraphicsState()
    }
}
