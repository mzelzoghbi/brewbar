import CoreGraphics

private func line(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat) -> CGPath {
    let path = CGMutablePath()
    path.move(to: CGPoint(x: x1, y: y1))
    path.addLine(to: CGPoint(x: x2, y: y2))
    return path
}

/// Angles are in degrees, clockwise from three o'clock, because y points down.
private func arc(_ x: CGFloat, _ y: CGFloat, radius: CGFloat, from start: CGFloat, sweep: CGFloat) -> CGPath {
    let path = CGMutablePath()
    path.addRelativeArc(center: CGPoint(x: x, y: y), radius: radius, startAngle: start * .pi / 180, delta: sweep * .pi / 180)
    return path
}

private func dot(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> CGPath {
    CGPath(ellipseIn: CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2), transform: nil)
}

extension Glyph {
    func drawSlashes(_ pen: GlyphPen) {
        for slot in 0..<3 {
            let x = 6.6 * CGFloat(slot)
            pen.gauge(line(3 + x, 19.5, 7.8 + x, 4.5), length: hypot(4.8, 15), width: 3.6, slot: slot)
        }
    }

    func drawArches(_ pen: GlyphPen) {
        for (slot, radius) in [10, 6.2, 2.4].enumerated() {
            pen.gauge(arc(12, 18, radius: radius, from: 180, sweep: 180), length: .pi * radius, width: 2.5, slot: slot)
        }
    }

    func drawDial(_ pen: GlyphPen) {
        pen.gauge(arc(12, 15, radius: 9.5, from: 180, sweep: 180), length: .pi * 9.5, width: 2.7, slot: 0)
        let angle = .pi * (1 - slots[1].value)
        pen.stroke(line(12, 15, 12 + 6.3 * cos(angle), 15 - 6.3 * sin(angle)), width: 2.5, slot: 1)
        pen.fill(dot(12, 15, 2.1, 2.1), slot: 1)
        pen.gauge(line(5, 21, 19, 21), length: 14, width: 2.4, slot: 2)
    }

    func drawHalo(_ pen: GlyphPen) {
        // Open for 100 degrees at the bottom.
        pen.gauge(arc(12, 11, radius: 9.4, from: 140, sweep: 260), length: 9.4 * 260 * .pi / 180, width: 2.5, slot: 0)
        for step in 0..<3 {
            let bar = line(8.5 + 3.5 * CGFloat(step), 14.6, 8.5 + 3.5 * CGFloat(step), 12 - 2.3 * CGFloat(step))
            if slots[1].value * 100 > Double(step) * 33 {
                pen.stroke(bar, width: 2.3, slot: 1)
            } else {
                pen.track(bar, width: 2.3)
            }
        }
        for (step, degrees) in [118, 99.5, 80.5, 62].enumerated() {
            let angle = degrees * .pi / 180
            let circle = dot(12 + 9.4 * cos(angle), 11 + 9.4 * sin(angle), 1.35, 1.35)
            if slots[2].value * 100 > Double(step) * 25 {
                pen.fill(circle, slot: 2)
            } else {
                pen.trackFill(circle)
            }
        }
    }

    func drawBuddy(_ pen: GlyphPen) {
        let context = pen.context
        let body = CGPath(roundedRect: CGRect(x: 2, y: 2, width: 20, height: 20), cornerWidth: 6, cornerHeight: 6, transform: nil)
        let level = 22 - 20 * slots[0].value
        let above = CGRect(x: 0, y: 0, width: Self.box, height: level)
        let below = CGRect(x: 0, y: level, width: Self.box, height: Self.box - level)

        pen.trackFill(body)
        context.saveGState()
        context.clip(to: below)
        pen.fill(body, slot: 0)
        context.restoreGState()

        // Eyes open and the mouth curls up as things go well.
        let eye = 0.5 + 1.8 * slots[2].mood
        let smile = slots[1].mood * 8 - 3.2
        let mouth = CGMutablePath()
        mouth.move(to: CGPoint(x: 8, y: 16 - smile / 4))
        mouth.addQuadCurve(to: CGPoint(x: 16, y: 16 - smile / 4), control: CGPoint(x: 12, y: 16 + smile * 0.75))

        for (clip, isFilled) in [(above, false), (below, true)] {
            context.saveGState()
            context.clip(to: clip)
            // A template image keeps only opacity, so on the fill Mono cuts the face out instead of colouring it.
            if isFilled, pen.isMono { context.setBlendMode(.clear) }
            let color = isFilled ? Token.onInk.cgColor(dark: dark) : pen.ink
            context.setFillColor(color)
            context.setStrokeColor(color)
            context.addPath(dot(8.3, 10, 1.8, eye))
            context.addPath(dot(15.7, 10, 1.8, eye))
            context.fillPath()
            context.addPath(mouth)
            context.setLineWidth(2)
            context.setLineCap(.round)
            context.strokePath()
            context.restoreGState()
        }
    }
}
