import ServiceManagement
import SwiftUI

enum SettingsTab: String, CaseIterable, Identifiable {
    case icon = "Icon", general = "General"
    var id: Self { self }
    var symbol: LineIcon { self == .icon ? .window : .settings }
}

struct SettingsView: View {
    let store: ReadingStore
    let settings: SettingsStore
    @State var tab = SettingsTab.icon

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 2) {
                ForEach(SettingsTab.allCases) { item in
                    Button { tab = item } label: {
                        HStack(spacing: 8) {
                            LineIconView(icon: item.symbol)
                            Text(item.rawValue).bodyText()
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
                    case .general: GeneralSettings()
                    }
                }
                .padding(18)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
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
            HStack(spacing: 8) {
                ForEach(IconShape.allCases, id: \.self) { shape in shapeButton(shape, readings: readings) }
            }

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
                Text("Colour").bodyText(.semibold).accessibilityAddTraits(.isHeader)
                WrapLayout(spacing: 6) {
                    ForEach(IconPalette.allCases, id: \.self) { palette in paletteButton(palette) }
                }
            }

            RowGroup {
                Row("Finish", note: finishNote, isFirst: true) {
                    SegmentedChoice(label: "Finish", options: finishes.map { ($0, $0.title) }, selection: finishBinding)
                }
                if settings.icon.shape != .buddy {
                    Row("Weight") {
                        SegmentedChoice(label: "Weight", options: IconWeight.allCases.map { ($0, $0.title) },
                                        selection: $settings.icon.weight)
                    }
                }
                Row("Icon size") {
                    SegmentedChoice(label: "Icon size", options: IconSize.allCases.map { ($0, $0.title) },
                                    selection: $settings.icon.size)
                }
                Row("Show the first reading as a number") {
                    LabelledSwitch(label: "Show the first reading as a number", isOn: $settings.icon.showsNumber)
                }
            }
        }
    }

    private var finishes: [IconFinish] {
        settings.icon.shape == .buddy ? [.solid, .gradient] : IconFinish.allCases
    }

    private var finishNote: String? {
        settings.icon.finish == .gradient && settings.icon.palette.colors == nil
            ? "Gradient needs a colour other than Automatic or Mono" : nil
    }

    private var finishBinding: Binding<IconFinish> {
        Binding { settings.icon.effectiveFinish } set: { settings.icon.finish = $0 }
    }

    private func slotBinding(_ slot: Int, current: [ReadingID]) -> Binding<ReadingID> {
        Binding { current[slot] } set: {
            var slots = current
            slots[slot] = $0
            settings.icon.slots = slots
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

private struct GeneralSettings: View {
    // The system is the only record of this, so ask it instead of keeping our own flag.
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
    @State private var problem: String?

    var body: some View {
        RowGroup {
            Row("Open at login", note: problem, isFirst: true) {
                LabelledSwitch(label: "Open at login", isOn: Binding { opensAtLogin } set: { setOpensAtLogin($0) })
            }
            ValueRow(title: "Version", value: "\(AppInfo.version) (\(AppInfo.build))")
            Row("Quit Brewbar") { TextButton(title: "Quit") { NSApp.terminate(nil) } }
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
            problem = "macOS did not allow this. Check Login Items in System Settings."
        }
        if SMAppService.mainApp.status == .requiresApproval {
            problem = "Turn Brewbar on under Login Items in System Settings."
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
