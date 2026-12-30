import CoreGraphics

enum TextLayout: String, CaseIterable, Sendable {
    case picture, above, below, left, right, over, poster

    var title: String {
        switch self {
        case .picture: L("Picture")
        case .above: L("Above")
        case .below: L("Below")
        case .left: L("Left")
        case .right: L("Right")
        case .over: L("Over")
        case .poster: L("Poster")
        }
    }

    var isSide: Bool { self == .left || self == .right }
}

enum Typeface: String, CaseIterable, Sendable {
    case sans, serif, rounded, mono

    var title: String {
        switch self {
        case .sans: "Sans"
        case .serif: "Serif"
        case .rounded: "Rounded"
        case .mono: "Mono"
        }
    }
}

enum PictureShape: String, CaseIterable, Sendable {
    case rounded, circle, arch

    var title: String {
        switch self {
        case .rounded: L("Rounded")
        case .circle: L("Circle")
        case .arch: L("Arch")
        }
    }
}

enum FrameRatio: String, CaseIterable, Sendable {
    case auto, wide = "16:9", square = "1:1", portrait = "4:5", tall = "9:16"

    var title: String { self == .auto ? L("Auto") : rawValue }

    var value: CGFloat? {
        switch self {
        case .auto: nil
        case .wide: 16 / 9
        case .square: 1
        case .portrait: 4 / 5
        case .tall: 9 / 16
        }
    }
}

enum Backdrop: String, CaseIterable, Sendable {
    case dune, nile, paper, ink, palm, coral, fig, sky, match, none

    /// Two gradient colours and the text colour. Nil for Match and None.
    var colors: (from: UInt32, to: UInt32, text: UInt32)? {
        switch self {
        case .dune: (0xF3D9B8, 0xD98F63, 0x3A1D10)
        case .nile: (0x0F5E74, 0x0B2F45, 0xFFFFFF)
        case .paper: (0xF4F3F0, 0xF4F3F0, 0x17181A)
        case .ink: (0x2B2E35, 0x101114, 0xFFFFFF)
        case .palm: (0xCFE3B4, 0x5D9A63, 0x12301B)
        case .coral: (0xFF9D7D, 0xD9482F, 0x3D0C04)
        case .fig: (0x5A2A6B, 0x241033, 0xFFFFFF)
        case .sky: (0xD3E9F5, 0x7DB4D6, 0x0C2A3D)
        case .match, .none: nil
        }
    }

    var title: String {
        switch self {
        case .match: L("From the picture")
        case .none: L("No backdrop")
        default: rawValue.capitalized
        }
    }
}

/// Everything around the picture. Lengths are shares of the frame width.
struct StudioLook: Equatable, Sendable {
    var layout = TextLayout.picture
    var typeface = Typeface.sans
    var title = ""
    var subtitle = ""
    /// Percent of the frame width.
    var titleSize = 5.2
    var backdrop = Backdrop.dune
    var space = 7.0
    var shadow = 55.0
    var shape = PictureShape.rounded
    var corners = 14.0
    var ratio = FrameRatio.auto
}

/// Where everything goes, for a frame 1000 wide. Any other size is this one, scaled, so the export always matches the preview.
struct StudioLayout: Equatable, Sendable {
    static let width: CGFloat = 1000

    var size: CGSize
    var picture: CGRect
    /// Nil without text.
    var text: CGRect?
    var titleSize: CGFloat
    var subtitleSize: CGFloat
    var textGap: CGFloat
    var corners: (top: CGFloat, bottom: CGFloat)

    static func == (a: StudioLayout, b: StudioLayout) -> Bool {
        a.size == b.size && a.picture == b.picture && a.text == b.text && a.corners == b.corners
    }

    /// `measure` returns the height of the text at a width, a headline size, a second line size and the gap between them.
    init(look: StudioLook, picture source: CGSize, measure: (CGFloat, CGFloat, CGFloat, CGFloat) -> CGFloat) {
        let w = Self.width, hasText = look.layout != .picture && !(look.title.isEmpty && look.subtitle.isEmpty)
        let layout = hasText ? look.layout : .picture
        let side = layout.isSide, over = layout == .over, none = layout == .picture, poster = layout == .poster
        let aspect: CGFloat = switch look.shape {
        case .rounded: source.width / max(source.height, 1)
        case .circle: 1
        case .arch: 0.82
        }
        let pad = w * look.space / 100, gap = none || over ? 0 : w * 0.035
        titleSize = w * look.titleSize / 100 * (side ? 0.8 : 1)
        subtitleSize = max(9, w * look.titleSize / 100 * 0.42)
        textGap = w * 0.012

        let textWidth = side ? (w - 2 * pad) * 0.36 : min(w - 2 * pad, w * 0.8)
        let textHeight = none || over ? 0 : measure(textWidth, titleSize, subtitleSize, textGap)
        let above = side ? 0 : textHeight
        let room = side ? w - 2 * pad - textWidth - gap : w - 2 * pad

        var pw: CGFloat, ph: CGFloat, h: CGFloat
        if let ratio = look.ratio.value {
            h = w / ratio
            let rest = h - 2 * pad - above - (side ? 0 : gap)
            pw = poster ? room : min(room, max(20, rest) * aspect)
            ph = pw / aspect
        } else {
            pw = look.shape != .rounded && !side ? room * 0.62 : room
            ph = pw / aspect
            h = poster ? pad + above + gap + ph * 0.72 : max(ph, side ? textHeight : 0) + 2 * pad + above + (side ? 0 : gap)
        }

        var picture = CGRect(x: (w - pw) / 2, y: (h - ph) / 2, width: pw, height: ph), text: CGRect?
        var pinned = false
        switch layout {
        case .picture: break
        case .above, .below:
            let top = (h - above - gap - ph) / 2, textFirst = layout == .above
            text = CGRect(x: (w - textWidth) / 2, y: textFirst ? top : top + ph + gap, width: textWidth, height: textHeight)
            picture.origin.y = textFirst ? top + textHeight + gap : top
        case .left, .right:
            let start = (w - textWidth - gap - pw) / 2, textFirst = layout == .left
            text = CGRect(x: textFirst ? start : start + pw + gap, y: (h - textHeight) / 2, width: textWidth, height: textHeight)
            picture.origin.x = textFirst ? start + textWidth + gap : start
        case .over:
            // The text sits on the lower part of the picture, on a dark fade of its own.
            let inner = pw - w * 0.07, height = measure(inner, titleSize, subtitleSize, textGap)
            text = CGRect(x: picture.minX + w * 0.035, y: picture.maxY - w * 0.03 - height, width: inner, height: height)
        case .poster:
            // Tall frames pin the picture to the bottom edge and centre the text above it.
            let rest = h - pad - textHeight - gap - ph
            pinned = look.ratio != .auto && rest > 0
            text = CGRect(x: (w - textWidth) / 2, y: pad + (pinned ? rest / 2 : 0), width: textWidth, height: textHeight)
            picture.origin.y = pinned ? h - ph : pad + textHeight + gap
        }

        let radius: CGFloat = switch look.shape {
        case .rounded: min(look.corners * w / 1100, min(pw, ph) / 2)
        case .circle, .arch: pw / 2
        }
        let bottom: CGFloat = look.shape == .arch ? pw * 0.03 : radius
        corners = (radius, pinned && look.shape == .rounded ? 0 : bottom)
        size = CGSize(width: w, height: h)
        self.picture = picture
        self.text = text
    }
}
