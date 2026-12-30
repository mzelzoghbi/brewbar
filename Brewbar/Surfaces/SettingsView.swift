import ServiceManagement
import SwiftUI

enum SettingsTab: String, CaseIterable, Identifiable {
    case icon, readings, profiles, moments, capture, prayer, claude, general
    var id: Self { self }

    var title: String {
        switch self {
        case .icon: L("Icon")
        case .readings: L("Readings")
        case .moments: L("Moments")
        case .profiles: L("Profiles")
        case .capture: L("Capture")
        case .prayer: L("Prayer")
        case .claude: "Claude"
        case .general: L("General")
        }
    }

    var symbol: LineIcon {
        switch self {
        case .icon: .window
        case .readings: .up
        case .moments: .bell
        case .profiles: .profile
        case .capture: .area
        case .prayer: .prayer
        case .claude: .claude
        case .general: .settings
        }
    }
}

@MainActor @Observable
final class SettingsModel {
    var tab: SettingsTab
    init(tab: SettingsTab = .icon) { self.tab = tab }
}

struct SettingsView: View {
    let store: ReadingStore
    let settings: SettingsStore
    let model: SettingsModel

    var body: some View {
        let tab = model.tab
        HStack(spacing: 0) {
            VStack(spacing: 2) {
                ForEach(SettingsTab.allCases) { item in
                    Button { model.tab = item } label: {
                        HStack(spacing: 8) {
                            LineIconView(icon: item.symbol)
                            Text(item.title).bodyText()
                            Spacer()
                        }
                        .padding(.horizontal, 9).frame(minHeight: 32)
                    }
                    .buttonStyle(BrewButtonStyle(kind: tab == item ? .selected : .plain, radius: 8))
                    .accessibilityAddTraits(tab == item ? .isSelected : [])
                }
                Spacer()
            }
            .padding(10)
            .frame(width: 172)
            .background(.token(.fill))
            Rectangle().fill(.token(.line)).frame(width: 0.5)
            ScrollView {
                Group {
                    switch tab {
                    case .icon: IconSettings(store: store, settings: settings)
                    case .readings: ReadingSettings(store: store, settings: settings)
                    case .moments: MomentSettings(settings: settings)
                    case .profiles: ProfileSettings(store: store, settings: settings)
                    case .capture: CaptureSettings(settings: settings)
                    case .prayer: PrayerSettings(settings: settings)
                    case .claude: ClaudeSettings(status: store.claude, settings: settings)
                    case .general: GeneralSettings(settings: settings)
                    }
                }
                .padding(18)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .spoken(in: settings.language)
        .foregroundStyle(.token(.ink))
        .background(.token(.solid))
    }
}

private struct IconSettings: View {
    let store: ReadingStore
    @Bindable var settings: SettingsStore

    var body: some View {
        let slots = store.slots(for: settings.icon)
        let readings = slots.map(store.reading)
        VStack(alignment: .leading, spacing: 16) {
            ShapePicker(settings: settings, readings: readings)

            HStack(spacing: 26) {
                GlyphView(style: settings.icon, readings: readings, size: 116)
                VStack(spacing: 10) {
                    ForEach(0..<3, id: \.self) { slot in
                        HStack {
                            Text(settings.icon.shape.slotNames[slot]).bodyText()
                            Spacer()
                            Picker(settings.icon.shape.slotNames[slot], selection: slotBinding(slot, current: slots)) {
                                ForEach(store.available) { Text($0.title).tag($0) }
                            }
                            .labelsHidden().fixedSize()
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(L("Colour")).bodyText(.semibold).accessibilityAddTraits(.isHeader)
                WrapLayout(spacing: 6) {
                    ForEach(IconPalette.allCases, id: \.self) { palette in paletteButton(palette) }
                }
            }

            RowGroup {
                Row(L("Finish"), note: finishNote, isFirst: true) {
                    SegmentedChoice(label: L("Finish"), options: finishes.map { ($0, $0.title) }, selection: finishBinding)
                }
                if settings.icon.shape != .buddy {
                    Row(L("Weight")) {
                        SegmentedChoice(label: L("Weight"), options: IconWeight.allCases.map { ($0, $0.title) },
                                        selection: $settings.icon.weight)
                    }
                }
                Row(L("Icon size")) {
                    let size = Format.number(settings.icon.points, digits: 1)
                    BrewSlider(label: L("Icon size"), value: $settings.icon.points, range: IconStyle.sizes, step: 0.5, spoken: size)
                        .frame(width: 170)
                    Text(size).bodyText(.semibold).frame(width: 36, alignment: .trailing).accessibilityHidden(true)
                }
                Row(L("Show the first reading as a number")) {
                    LabelledSwitch(label: L("Show the first reading as a number"), isOn: $settings.icon.showsNumber)
                }
            }
        }
    }

    private var finishes: [IconFinish] {
        settings.icon.shape == .buddy ? [.solid, .gradient] : IconFinish.allCases
    }

    private var finishNote: String? {
        settings.icon.finish == .gradient && settings.icon.palette.colors == nil
            ? L("Gradient needs a colour other than Automatic or Mono") : nil
    }

    private var finishBinding: Binding<IconFinish> {
        Binding { settings.icon.effectiveFinish } set: { settings.icon.finish = $0 }
    }

    private func slotBinding(_ slot: Int, current: [ReadingID]) -> Binding<ReadingID> {
        Binding { current[slot] } set: {
            var slots = current
            slots[slot] = $0
            settings.setSlots(slots)
        }
    }

    private func paletteButton(_ palette: IconPalette) -> some View {
        let isSelected = settings.icon.palette == palette
        return Button { settings.icon.palette = palette } label: {
            HStack(spacing: 7) {
                Circle().fill(swatch(palette)).frame(width: 13, height: 13)
                Text(palette.title).bodyText(.medium)
            }
            .padding(.horizontal, 13).frame(minHeight: 32)
        }
        .buttonStyle(BrewButtonStyle(kind: isSelected ? .selected : .filled))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func swatch(_ palette: IconPalette) -> AnyShapeStyle {
        if let (first, second) = palette.colors {
            return AnyShapeStyle(LinearGradient(colors: [Color(cgColor: .hex(first)), Color(cgColor: .hex(second))],
                                                startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        if palette == .mono { return AnyShapeStyle(.foreground) }
        let thirds: [Gradient.Stop] = [
            .init(color: .token(.green), location: 0), .init(color: .token(.green), location: 0.33),
            .init(color: .token(.coral), location: 0.33), .init(color: .token(.coral), location: 0.66),
            .init(color: .token(.blue), location: 0.66), .init(color: .token(.blue), location: 1),
        ]
        return AnyShapeStyle(AngularGradient(stops: thirds, center: .center, angle: .degrees(-90)))
    }
}

/// The five shapes, drawn with the live readings.
struct ShapePicker: View {
    @Bindable var settings: SettingsStore
    let readings: [Reading]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(IconShape.allCases, id: \.self) { shape in shapeButton(shape, readings: readings) }
        }
    }

    private func shapeButton(_ shape: IconShape, readings: [Reading]) -> some View {
        var preview = settings.icon
        preview.shape = shape
        let isSelected = settings.icon.shape == shape
        return Button { settings.icon.shape = shape } label: {
            VStack(spacing: 7) {
                GlyphView(style: preview, readings: readings, size: 38)
                Text(shape.title).bodyText(.medium)
            }
            .padding(.top, 12).padding(.bottom, 9)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(BrewButtonStyle(radius: 13))
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(.token(.ink), lineWidth: 2).padding(-4)
            }
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// What the icon unfolds into when you point at it.
private struct ReadingSettings: View {
    let store: ReadingStore
    @Bindable var settings: SettingsStore

    var body: some View {
        let chosen = settings.choices.unfold.filter(store.available.contains)
        let others = store.available.filter { !chosen.contains($0) }
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Point at the icon and it opens into these. Pick up to five.")).bodyText().foregroundStyle(.token(.dim))
            RowGroup {
                if chosen.isEmpty {
                    Row(L("Nothing chosen yet"), isFirst: true) { EmptyView() }
                }
                ForEach(Array(chosen.enumerated()), id: \.element) { index, id in
                    Row(title: id.title, isFirst: index == 0) {
                        LineIconView(icon: id.icon).foregroundStyle(.token(id.tint))
                    } trailing: {
                        HStack(spacing: 0) {
                            IconButton(icon: .up, label: L("Move %@ up", id.title)) { move(chosen, index, by: -1) }
                                .disabled(index == 0).opacity(index == 0 ? 0.3 : 1)
                            IconButton(icon: .down, label: L("Move %@ down", id.title)) { move(chosen, index, by: 1) }
                                .disabled(index == chosen.count - 1).opacity(index == chosen.count - 1 ? 0.3 : 1)
                            IconButton(icon: .remove, label: L("Remove %@", id.title)) {
                                settings.choices.unfold = chosen.filter { $0 != id }
                            }
                        }
                    }
                }
            }
            if !others.isEmpty {
                Text(L("Add")).bodyText(.semibold).accessibilityAddTraits(.isHeader)
                WrapLayout(spacing: 6) {
                    ForEach(others) { id in
                        Button { settings.choices.unfold = chosen + [id] } label: {
                            HStack(spacing: 7) {
                                LineIconView(icon: id.icon)
                                Text(id.title).bodyText(.medium)
                            }
                            .padding(.horizontal, 13).frame(minHeight: 32)
                        }
                        .buttonStyle(BrewButtonStyle())
                        .disabled(chosen.count >= SettingsStore.unfoldLimit)
                        .opacity(chosen.count >= SettingsStore.unfoldLimit ? 0.4 : 1)
                    }
                }
            }
        }
    }

    private func move(_ chosen: [ReadingID], _ index: Int, by step: Int) {
        var list = chosen
        guard list.indices.contains(index + step) else { return }
        list.swapAt(index, index + step)
        settings.choices.unfold = list
    }
}

private struct MomentSettings: View {
    @Bindable var settings: SettingsStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("The icon speaks up for three seconds, then folds away.")).bodyText().foregroundStyle(.token(.dim))
            RowGroup {
                ForEach(Moment.Kind.choosable, id: \.self) { kind in
                    Row(kind.title, isFirst: kind == Moment.Kind.choosable.first) {
                        LabelledSwitch(label: kind.title, isOn: Binding { !settings.choices.silenced.contains(kind) } set: { isOn in
                            if isOn { settings.choices.silenced.remove(kind) } else { settings.choices.silenced.insert(kind) }
                        })
                    }
                }
            }
        }
    }
}

private struct GeneralSettings: View {
    @Bindable var settings: SettingsStore

    var body: some View {
        VStack(spacing: 16) {
            RowGroup {
                Row(L("Language"), isFirst: true) {
                    Picker(L("Language"), selection: Binding { settings.language } set: { settings.choices.language = $0 }) {
                        ForEach(Language.allCases) { Text(verbatim: $0.title).tag($0) }
                    }
                    .labelsHidden().fixedSize()
                }
                Row(L("Glass panel"), note: L("Turn it off for a plain background that is easier to read.")) {
                    LabelledSwitch(label: L("Glass panel"), isOn: $settings.choices.usesGlass)
                }
            }
            system
        }
    }

    private var system: some View {
        RowGroup {
            LoginRow(isFirst: true)
            ValueRow(title: L("Version"), value: "\(AppInfo.version) (\(AppInfo.build))")
            Row(L("Quit Brewbar")) { TextButton(title: L("Quit")) { NSApp.terminate(nil) } }
        }
    }
}

/// Opens Brewbar when the user logs in. The system is the only record of this, so ask it instead of keeping our own flag.
struct LoginRow: View {
    let isFirst: Bool
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
    @State private var problem: String?

    var body: some View {
        Row(L("Open at login"), note: problem, isFirst: isFirst) {
            LabelledSwitch(label: L("Open at login"), isOn: Binding { opensAtLogin } set: { setOpensAtLogin($0) })
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            opensAtLogin = SMAppService.mainApp.status == .enabled
        }
    }

    private func setOpensAtLogin(_ isOn: Bool) {
        problem = nil
        do {
            if isOn { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            problem = L("macOS did not allow this. Check Login Items in System Settings.")
        }
        if SMAppService.mainApp.status == .requiresApproval {
            problem = L("Turn Brewbar on under Login Items in System Settings.")
            SMAppService.openSystemSettingsLoginItems()
        }
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }
}

/// Places items left to right and starts a new line when one does not fit.
struct WrapLayout: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(subviews, width: proposal.width ?? .infinity).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, origin) in zip(subviews, arrange(subviews, width: bounds.width).origins) {
            view.place(at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y), proposal: .unspecified)
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> (size: CGSize, origins: [CGPoint]) {
        var origins: [CGPoint] = [], x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += line + spacing
                line = 0
            }
            origins.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            line = max(line, size.height)
            widest = max(widest, x - spacing)
        }
        return (CGSize(width: widest, height: y + line), origins)
    }
}
