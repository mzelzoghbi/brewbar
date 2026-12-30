import AppKit
import CoreGraphics

/// Something the user put on the picture. Positions are pixels from its top left.
struct Mark: Equatable, Identifiable, Sendable {
    enum Kind: Equatable, Sendable {
        case hide(HideMode, isSecret: Bool)
        case arrow, box
        case step(Int)
        case label(String)
    }

    var id = UUID()
    var kind: Kind
    var start: CGPoint
    var end: CGPoint

    var rect: CGRect {
        CGRect(x: min(start.x, end.x), y: min(start.y, end.y), width: abs(end.x - start.x), height: abs(end.y - start.y))
    }

    var isHiding: Bool { if case .hide = kind { true } else { false } }
}

enum HideMode: String, CaseIterable, Sendable {
    case blur, pixels, solid

    var title: String {
        switch self {
        case .blur: L("Blur")
        case .pixels: L("Pixels")
        case .solid: L("Solid")
        }
    }
}

/// Draws the marks into the picture itself, so nothing hidden is left underneath.
enum MarkPainter {
    static let color = CGColor.hex(0xE5391F)
    static let cover = CGColor.hex(0x16181C)

    static func paint(_ marks: [Mark], on image: CGImage) -> CGImage {
        guard !marks.isEmpty, let context = context(image.width, image.height) else { return image }
        let size = CGSize(width: image.width, height: image.height), unit = max(size.width, size.height) / 1400
        context.draw(image, in: CGRect(origin: .zero, size: size))
        // From here on, count from the top left like everything else.
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: 1, y: -1)
        for mark in marks {
            context.saveGState()
            if case .hide(let mode, let isSecret) = mark.kind {
                hide(mark.rect, isSecret ? .solid : mode, of: image, in: context, unit: unit)
            } else {
                draw(mark, in: context, unit: unit)
            }
            context.restoreGState()
        }
        return context.makeImage() ?? image
    }

    static func context(_ width: Int, _ height: Int) -> CGContext? {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    private static func hide(_ area: CGRect, _ mode: HideMode, of image: CGImage, in context: CGContext, unit: CGFloat) {
        // Whole pixels only, or half covered edges would let the text shine through.
        let rect = area.integral.intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard rect.width >= 2, rect.height >= 2 else { return }
        let cell = (mode == .pixels ? 15 : 19) * unit
        let columns = max(1, Int((rect.width / cell).rounded())), rows = max(1, Int((rect.height / cell).rounded()))
        guard mode != .solid, let part = image.cropping(to: rect), let small = Self.context(columns, rows) else {
            context.setFillColor(cover)
            context.fill(rect)
            return
        }
        // Averages each cell. Only these few colours go back into the picture.
        small.interpolationQuality = .high
        small.draw(part, in: CGRect(x: 0, y: 0, width: columns, height: rows))
        guard let averaged = small.makeImage() else { return }
        context.clip(to: rect)
        context.setFillColor(.hex(0xFFFFFF))
        context.fill(rect)
        context.interpolationQuality = mode == .blur ? .high : .none
        context.translateBy(x: rect.minX, y: rect.maxY)
        context.scaleBy(x: 1, y: -1)
        context.draw(averaged, in: CGRect(origin: .zero, size: rect.size))
    }

    private static func font(_ size: CGFloat, _ weight: NSFont.Weight) -> NSFont { .systemFont(ofSize: size, weight: weight) }

    private static func write(_ text: String, _ font: NSFont, in context: CGContext, at place: (CGSize) -> CGPoint) {
        let string = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: NSColor.white])
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        string.draw(at: place(string.size()))
        NSGraphicsContext.restoreGraphicsState()
    }

    static func labelSize(_ text: String, unit: CGFloat) -> CGSize {
        CGSize(width: (text as NSString).size(withAttributes: [.font: font(30 * unit, .semibold)]).width + 36 * unit, height: 56 * unit)
    }

    private static func draw(_ mark: Mark, in context: CGContext, unit: CGFloat) {
        context.setStrokeColor(color)
        context.setFillColor(color)
        context.setLineWidth(7 * unit)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        switch mark.kind {
        case .hide: break
        case .box:
            let radius = min(12 * unit, mark.rect.width / 2, mark.rect.height / 2)
            context.addPath(CGPath(roundedRect: mark.rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
            context.strokePath()
        case .arrow:
            let angle = atan2(mark.end.y - mark.start.y, mark.end.x - mark.start.x), head = 30 * unit
            func side(_ turn: CGFloat) -> CGPoint { CGPoint(x: mark.end.x - head * cos(angle + turn), y: mark.end.y - head * sin(angle + turn)) }
            context.move(to: mark.start)
            context.addLine(to: mark.end)
            context.move(to: side(-0.5))
            context.addLine(to: mark.end)
            context.addLine(to: side(0.5))
            context.strokePath()
        case .step(let number):
            let radius = 27 * unit
            context.fillEllipse(in: CGRect(x: mark.start.x - radius, y: mark.start.y - radius, width: radius * 2, height: radius * 2))
            write("\(number)", font(30 * unit, .bold), in: context) { CGPoint(x: mark.start.x - $0.width / 2, y: mark.start.y - $0.height / 2) }
        case .label(let text):
            let size = labelSize(text, unit: unit), rect = CGRect(x: mark.start.x, y: mark.start.y - size.height / 2, width: size.width, height: size.height)
            context.addPath(CGPath(roundedRect: rect, cornerWidth: 14 * unit, cornerHeight: 14 * unit, transform: nil))
            context.fillPath()
            write(text, font(30 * unit, .semibold), in: context) { CGPoint(x: rect.minX + 18 * unit, y: rect.midY - $0.height / 2) }
        }
    }
}
