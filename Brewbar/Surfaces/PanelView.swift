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
    let location: LocationAccess
    let sampler: Sampler
    var openSettings: () -> Void = {}
    var onResize: (CGSize) -> Void = { _ in }

    var body: some View {
        Group {
            if let page = model.page {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        IconButton(icon: .back, label: L("Back")) { model.page = nil }
                        Text(page.title).titleText().accessibilityAddTraits(.isHeader)
                    }
                    ReadingPage(id: page, store: store, location: location, sampler: sampler)
                }
            } else {
                HomeView(store: store, open: { model.page = $0 }, openSettings: openSettings)
            }
        }
        .spoken(in: settings.language)
        .foregroundStyle(.token(.ink))
        .padding(14)
        .frame(width: Self.width)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { onResize($0) }
    }
}

extension View {
    /// Mirrors the layout for Arabic, and starts over when the language changes so every text is looked up again.
    func spoken(in language: Language) -> some View {
        id(language)
            .environment(\.locale, language.locale)
            .environment(\.layoutDirection, language.isRightToLeft ? .rightToLeft : .leftToRight)
    }
}

/// One row for each reading. Sound also has its slider here.
struct HomeView: View {
    let store: ReadingStore
    let open: (ReadingID) -> Void
    let openSettings: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            VStack(spacing: 0) {
                ForEach(store.available) { id in
                    row(store.reading(id))
                    if id == .sound, let sound = store.sound {
                        VolumeSlider(sound: sound).padding(.leading, 50).padding(.trailing, 8).padding(.bottom, 6)
                    }
                }
            }
            HStack {
                Text("Brewbar \(AppInfo.version)").captionText().padding(.leading, 4)
                Spacer()
                IconButton(icon: .settings, label: L("Settings"), action: openSettings)
            }
        }
    }

    private func row(_ reading: Reading) -> some View {
        let id = reading.id
        let isOff = id == .wifi && store.wifi?.isOn == false || id == .bluetooth && store.bluetooth?.isOn == false
        return Button { open(id) } label: {
            HStack(spacing: 10) {
                LineIconView(icon: id.icon, size: 18)
                    .foregroundStyle(isOff ? .token(.ink) : Color.white)
                    .frame(width: 32, height: 32)
                    .background(isOff ? .token(.fillStrong) : id.tint.badgeColor, in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text(id.title).bodyText(.semibold)
                    if !reading.note.isEmpty { Text(reading.note).captionText().lineLimit(1) }
                }
                Spacer(minLength: 8)
                Text(reading.valueText).bodyText(.semibold).fixedSize()
                // The back arrow, turned to point forward.
                LineIconView(icon: .back, size: 14).pointsForward().foregroundStyle(.token(.dim)).opacity(0.7)
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 43)
        }
        .buttonStyle(BrewButtonStyle(kind: .plain, radius: 11))
        .accessibilityLabel([id.title, reading.valueText == "–" ? L("%@ not available", id.title) : reading.valueText, reading.note]
            .filter { !$0.isEmpty }.joined(separator: ", "))
    }
}

struct VolumeSlider: View {
    let sound: SoundInfo

    var body: some View {
        if let volume = sound.volume {
            BrewSlider(label: L("Volume"), value: Binding { sound.isMuted ? 0 : volume } set: { SoundSystem.setVolume($0) },
                       range: 0...1, spoken: sound.valueText)
        } else {
            Text(L("This device sets its own volume.")).captionText().frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
