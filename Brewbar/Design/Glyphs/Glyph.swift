import AppKit

/// Draws the live icon: one shape, three readings. Everything happens in a 24 x 24 box with y pointing down.
struct Glyph: Equatable, Sendable {
    struct Slot: Equatable, Sendable {
        /// 0 to 1
        var value: Double
        var tint: Token
        var isHighBad: Bool

        /// 1 is good news, 0 is bad news.
        var mood: Double { isHighBad ? 1 - value : value }
    }

    static let box: CGFloat = 24

    var style: IconStyle
    var slots: [Slot]
    var dark: Bool

    init(style: IconStyle, readings: [Reading], dark: Bool) {
        self.style = style
        self.dark = dark
        slots = readings.map { Slot(value: $0.fraction, tint: $0.id.tint, isHighBad: $0.id.isHighBad) }
    }

    /// Fills `size` points square from the origin. The context's y axis must point down.
    func draw(in context: CGContext, size: CGFloat) {
        precondition(slots.count == 3)
        context.saveGState()
        context.scaleBy(x: size / Self.box, y: size / Self.box)
        let pen = GlyphPen(context: context, style: style, slots: slots, dark: dark)
        switch style.shape {
        case .slashes: drawSlashes(pen)
        case .arches: drawArches(pen)
        case .dial: drawDial(pen)
        case .halo: drawHalo(pen)
        case .buddy: drawBuddy(pen)
        }
        context.restoreGState()
    }

    /// Where the drawing sits in the box.
    private var visible: CGRect {
        switch style.shape {
        case .slashes: CGRect(x: 1.2, y: 2.7, width: 21.6, height: 18.6)
        case .arches: CGRect(x: 0.75, y: 6.75, width: 22.5, height: 12.5)
        case .dial: CGRect(x: 1.15, y: 4.15, width: 21.7, height: 18.1)
        case .halo: CGRect(x: 1.35, y: 0.35, width: 21.3, height: 21.4)
        case .buddy: CGRect(x: 2, y: 2, width: 20, height: 20)
        }
    }

    /// The size of the visible drawing at a chosen height. Wide shapes stop at 1.25 times that height.
    func fitted(height: CGFloat) -> CGSize {
        let scale = min(height / visible.height, 1.25 * height / visible.width)
        return CGSize(width: visible.width * scale, height: visible.height * scale)
    }

    /// Draws so that the visible part fills `fitted(height:)` from the given corner.
    func draw(in context: CGContext, at origin: CGPoint, height: CGFloat) {
        let scale = fitted(height: height).height / visible.height
        context.saveGState()
        context.translateBy(x: origin.x - visible.minX * scale, y: origin.y - visible.minY * scale)
        draw(in: context, size: Self.box * scale)
        context.restoreGState()
    }
}

/// The marks every shape is made of.
struct GlyphPen {
    static let trackOpacity = 0.24
    static let trackFillOpacity = 0.22

    let context: CGContext
    let style: IconStyle
    let slots: [Glyph.Slot]
    let dark: Bool

    var ink: CGColor { Token.ink.cgColor(dark: dark) }
    var isMono: Bool { style.palette == .mono }

    private func color(_ slot: Int) -> CGColor {
        if let theme = style.palette.colors { return .hex(theme.0) }
        return isMono ? ink : slots[slot].tint.cgColor(dark: dark)
    }

    /// Fills the current clip with a slot's colour, which may be a gradient across the whole icon.
    private func pour(_ slot: Int) {
        if style.effectiveFinish == .gradient, let theme = style.palette.colors,
           let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                     colors: [CGColor.hex(theme.0), CGColor.hex(theme.1)] as CFArray, locations: nil) {
            context.drawLinearGradient(gradient, start: CGPoint(x: 3, y: 21), end: CGPoint(x: 21, y: 3),
                                       options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        } else {
            context.setFillColor(color(slot))
            context.fill(CGRect(x: 0, y: 0, width: Glyph.box, height: Glyph.box))
        }
    }

    func track(_ path: CGPath, width: CGFloat) {
        context.addPath(path)
        context.setLineWidth(width * style.weight.scale)
        context.setLineCap(.round)
        context.setStrokeColor(ink.copy(alpha: Self.trackOpacity)!)
        context.strokePath()
    }

    func stroke(_ path: CGPath, width: CGFloat, slot: Int, cap: CGLineCap = .round, dash: [CGFloat] = []) {
        context.saveGState()
        context.addPath(path)
        context.setLineWidth(width * style.weight.scale)
        context.setLineCap(cap)
        context.setLineDash(phase: 0, lengths: dash)
        context.replacePathWithStrokedPath()
        context.clip()
        pour(slot)
        context.restoreGState()
    }

    /// A track with its first part filled. `length` is the length of the path.
    func gauge(_ path: CGPath, length: CGFloat, width: CGFloat, slot: Int) {
        track(path, width: width)
        let value = slots[slot].value
        guard value > 0 else { return }
        if style.effectiveFinish == .steps {
            let steps = max(1, Int((value * 4).rounded()))
            var dash = Array(repeating: [0.19 * length, 0.08 * length], count: steps).flatMap { $0 }
            dash[dash.count - 1] = length * 3
            stroke(path, width: width, slot: slot, cap: .butt, dash: dash)
        } else {
            stroke(path, width: width, slot: slot, dash: [value * length, length * 3])
        }
    }

    func fill(_ path: CGPath, slot: Int) {
        context.saveGState()
        context.addPath(path)
        context.clip()
        pour(slot)
        context.restoreGState()
    }

    func trackFill(_ path: CGPath) {
        context.addPath(path)
        context.setFillColor(ink.copy(alpha: Self.trackFillOpacity)!)
        context.fillPath()
    }
}
