import SwiftUI

@MainActor @Observable
final class PanelModel {
    /// Nil is home.
    var page: ReadingID?
}

struct PanelView: View {
    static let width: CGFloat = 372

    let store: ReadingStore
    let settings: SettingsStore
    let model: PanelModel
    var openSettings: () -> Void = {}
    var onResize: (CGSize) -> Void = { _ in }

    var body: some View {
        Group {
            if let page = model.page {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        IconButton(icon: .back, label: "Back") { model.page = nil }
                        Text(page.title).titleText().accessibilityAddTraits(.isHeader)
                    }
                    ReadingPage(id: page, store: store)
                }
            } else {
                HomeView(store: store, style: settings.icon, open: { model.page = $0 }, openSettings: openSettings)
            }
        }
        .foregroundStyle(.token(.ink))
        .padding(14)
        .frame(width: Self.width)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { onResize($0) }
    }
}

struct HomeView: View {
    let store: ReadingStore
    let style: IconStyle
    let open: (ReadingID) -> Void
    let openSettings: () -> Void

    var body: some View {
        let readings = store.slots(for: style).map(store.reading)
        VStack(spacing: 10) {
            HStack(spacing: 18) {
                GlyphView(style: style, readings: readings, size: 78)
                VStack(spacing: 3) {
                    ForEach(Array(readings.enumerated()), id: \.offset) { _, reading in
                        Button { open(reading.id) } label: {
                            HStack {
                                Text(reading.id.title).bodyText().foregroundStyle(.token(.dim))
                                Spacer()
                                Text(reading.valueText).bodyText(.semibold)
                                    .foregroundStyle(.token(style.palette == .automatic ? reading.id.tint : .ink))
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(reading.spokenText)
                    }
                }
            }
            .padding(.horizontal, 6).padding(.top, 6).padding(.bottom, 4)

            Grid(horizontalSpacing: 6, verticalSpacing: 0) {
                let ids = store.available
                ForEach(Array(stride(from: 0, to: ids.count, by: 2)), id: \.self) { index in
                    GridRow {
                        tile(ids[index])
                        if index + 1 < ids.count { tile(ids[index + 1]) } else { Color.clear.frame(height: 1) }
                    }
                }
            }
            .padding(.horizontal, 5).padding(.vertical, 3)
            .lifted(radius: 14)

            HStack {
                Text("Brewbar \(AppInfo.version)").captionText().padding(.leading, 4)
                Spacer()
                IconButton(icon: .settings, label: "Settings", action: openSettings)
            }
        }
    }

    private func tile(_ id: ReadingID) -> some View {
        let reading = store.reading(id)
        return Button { open(id) } label: {
            HStack(spacing: 8) {
                LineIconView(icon: id.icon).foregroundStyle(.token(id.tint))
                VStack(alignment: .leading, spacing: 0) {
                    Text(id.title).captionText()
                    Text(reading.valueText).bodyText(.semibold)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8).padding(.vertical, 5)
            .frame(maxWidth: .infinity, minHeight: 36)
        }
        .buttonStyle(BrewButtonStyle(kind: .plain))
        .accessibilityLabel("\(id.title), \(reading.percent == nil ? "not available" : reading.valueText)")
    }
}
