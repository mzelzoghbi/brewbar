import SwiftUI

extension View {
    /// A lifted area on glass, for cards and groups of rows.
    func lifted(radius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background(.token(.lift), in: shape)
            .overlay(shape.strokeBorder(.token(.line), lineWidth: 0.5))
    }

    /// The design's focus ring. The system one ignores our corner radii.
    func focusRing(_ isFocused: Bool, radius: CGFloat) -> some View {
        overlay {
            if isFocused {
                RoundedRectangle(cornerRadius: radius + 2, style: .continuous)
                    .strokeBorder(.token(.blue), lineWidth: 2)
                    .padding(-3)
            }
        }
    }
}

/// The design's button: quiet fill, stronger on hover, a slight press. Selected or primary is ink.
struct BrewButtonStyle: ButtonStyle {
    enum Kind { case plain, filled, selected }
    var kind = Kind.filled
    var radius: CGFloat = 9

    func makeBody(configuration: Configuration) -> some View {
        Label(configuration: configuration, kind: kind, radius: radius)
    }

    private struct Label: View {
        let configuration: Configuration
        let kind: Kind
        let radius: CGFloat
        @State private var isHovered = false
        @Environment(\.isFocused) private var isFocused
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        private var fill: Color {
            switch kind {
            case .selected: .token(.ink)
            case .filled: .token(isHovered ? .fillStrong : .fill)
            case .plain: isHovered ? .token(.fill) : .clear
            }
        }

        var body: some View {
            configuration.label
                .foregroundStyle(.token(kind == .selected ? .onInk : .ink))
                .background(fill, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
                .contentShape(Rectangle())
                .opacity(configuration.isPressed ? 0.8 : 1)
                .scaleEffect(configuration.isPressed && !reduceMotion ? 0.985 : 1)
                .focusRing(isFocused, radius: radius)
                .focusEffectDisabled()
                .onHover { isHovered = $0 }
        }
    }
}

struct IconButton: View {
    let icon: LineIcon
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            LineIconView(icon: icon).pointsBack(icon == .back).frame(width: 32, height: 32)
        }
        .buttonStyle(BrewButtonStyle(kind: .plain))
        .accessibilityLabel(label)
        .help(label)
    }
}

struct TextButton: View {
    let title: String
    var isSelected = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).bodyText(.medium).padding(.horizontal, 13).frame(minHeight: 32)
        }
        .buttonStyle(BrewButtonStyle(kind: isSelected ? .selected : .filled))
    }
}

/// Thin progress bar in a reading's colour.
struct MeterBar: View {
    let fraction: Double
    let tint: Token
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            RoundedRectangle(cornerRadius: 3).fill(.token(.fillStrong))
            RoundedRectangle(cornerRadius: 3).fill(.token(tint))
                .frame(width: proxy.size.width * min(max(fraction, 0), 1))
                .animation(reduceMotion ? nil : .easeOut(duration: 0.6), value: fraction)
        }
        .frame(height: 6)
        .clipShape(RoundedRectangle(cornerRadius: 3))
        .accessibilityHidden(true)
    }
}

/// Rows with hairlines between them, on a lifted background.
struct RowGroup<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) { content }
            .padding(.horizontal, 5).padding(.vertical, 3)
            .lifted(radius: 14)
    }
}

struct Row<Leading: View, Trailing: View>: View {
    let title: String
    var note: String?
    var isFirst = false
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 10) {
            leading
            VStack(alignment: .leading, spacing: 1) {
                Text(title).bodyText()
                if let note { Text(note).captionText().fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .frame(minHeight: 36)
        .overlay(alignment: .top) {
            if !isFirst { Rectangle().fill(.token(.line)).frame(height: 0.5).padding(.horizontal, 8) }
        }
    }
}

extension Row where Leading == EmptyView {
    init(_ title: String, note: String? = nil, isFirst: Bool = false, @ViewBuilder trailing: () -> Trailing) {
        self.init(title: title, note: note, isFirst: isFirst, leading: { EmptyView() }, trailing: trailing)
    }
}

/// A row that only states a fact.
struct ValueRow: View {
    let title: String
    let value: String
    var isFirst = false

    var body: some View {
        Row(title, isFirst: isFirst) { Text(value).bodyText(.semibold) }
            .accessibilityElement(children: .combine)
    }
}

struct SegmentedChoice<Value: Hashable>: View {
    let label: String
    let options: [(value: Value, title: String)]
    @Binding var selection: Value

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.value) { option in
                let isSelected = option.value == selection
                Button { selection = option.value } label: {
                    Text(option.title).bodyText(.medium).padding(.horizontal, 10).frame(minWidth: 30, minHeight: 28)
                }
                .buttonStyle(BrewButtonStyle(kind: isSelected ? .selected : .plain, radius: 8))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(.token(.fill), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

struct BrewSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Switch(configuration: configuration)
    }

    private struct Switch: View {
        let configuration: Configuration
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            Button { configuration.isOn.toggle() } label: {
                Capsule().fill(.token(configuration.isOn ? .green : .fillStrong))
                    .frame(width: 38, height: 23)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Circle().fill(.white).shadow(color: .black.opacity(0.35), radius: 1.5, y: 1)
                            .frame(width: 19, height: 19).padding(2)
                    }
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: configuration.isOn)
            }
            .buttonStyle(BrewButtonStyle(kind: .plain, radius: 12))
        }
    }
}

struct LabelledSwitch: View {
    let label: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(label, isOn: $isOn).toggleStyle(BrewSwitchStyle())
            .accessibilityRepresentation { Toggle(label, isOn: $isOn) }
    }
}

/// A thin track with a white thumb. Follows the reading direction, like the system's.
struct BrewSlider: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double?
    let spoken: String
    @Environment(\.layoutDirection) private var direction
    @FocusState private var isFocused: Bool
    private static let thumb: CGFloat = 18

    private var fraction: Double {
        min(max((value - range.lowerBound) / (range.upperBound - range.lowerBound), 0), 1)
    }

    var body: some View {
        GeometryReader { proxy in
            let travel = proxy.size.width - Self.thumb
            ZStack(alignment: .leading) {
                Capsule().fill(.token(.fillStrong)).frame(height: 5)
                Capsule().fill(.token(.blue)).frame(width: Self.thumb / 2 + travel * fraction, height: 5)
                Circle().fill(.white).shadow(color: .black.opacity(0.35), radius: 1.5, y: 1)
                    .frame(width: Self.thumb, height: Self.thumb).offset(x: travel * fraction)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            // Global positions and the start edge, so the same sum works in both directions.
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                let x = direction == .rightToLeft ? proxy.size.width - drag.location.x : drag.location.x
                set(range.lowerBound + (x - Self.thumb / 2) / travel * (range.upperBound - range.lowerBound))
            })
        }
        .frame(height: 24)
        .focusable().focused($isFocused).focusEffectDisabled().focusRing(isFocused, radius: 8)
        .onMoveCommand { move in
            switch move {
            case .up: nudge(1)
            case .down: nudge(-1)
            case .right: nudge(direction == .rightToLeft ? -1 : 1)
            case .left: nudge(direction == .rightToLeft ? 1 : -1)
            default: break
            }
        }
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(spoken)
        .accessibilityAdjustableAction { nudge($0 == .increment ? 1 : -1) }
    }

    private func nudge(_ direction: Double) {
        set(value + direction * (step ?? (range.upperBound - range.lowerBound) / 16))
    }

    private func set(_ new: Double) {
        let stepped = step.map { (new / $0).rounded() * $0 } ?? new
        value = min(max(stepped, range.lowerBound), range.upperBound)
    }
}

struct Sparkline: View {
    let values: [Double]
    let tint: Token
    /// The scale never zooms in further than this, so a quiet line stays low.
    var floor = 10.0

    var body: some View {
        GeometryReader { proxy in
            let line = path(in: proxy.size)
            var area = line
            let _ = {
                guard values.count > 1 else { return }
                area.addLine(to: CGPoint(x: proxy.size.width, y: proxy.size.height))
                area.addLine(to: CGPoint(x: x(0, proxy.size.width), y: proxy.size.height))
                area.closeSubpath()
            }()
            area.fill(.token(tint).opacity(0.16))
            line.stroke(.token(tint), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
        .frame(height: 70)
        .accessibilityHidden(true)
    }

    /// The newest value is always at the right edge, so a short history grows from the right.
    private func x(_ index: Int, _ width: CGFloat) -> CGFloat {
        width * CGFloat(40 - values.count + index) / 39
    }

    private func path(in size: CGSize) -> Path {
        Path { path in
            let top = max(values.max() ?? 0, floor) * 1.15
            for (index, value) in values.enumerated() {
                let point = CGPoint(x: x(index, size.width), y: size.height - 2 - value / top * (size.height - 8))
                if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
        }
    }
}

struct GlyphView: View {
    let style: IconStyle
    let readings: [Reading]
    let size: CGFloat
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let glyph = Glyph(style: style, readings: readings, dark: colorScheme == .dark)
        Canvas { context, _ in
            context.withCGContext { glyph.draw(in: $0, size: size) }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
