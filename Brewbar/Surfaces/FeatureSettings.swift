import SwiftUI

struct ProfileSettings: View {
    let store: ReadingStore
    @Bindable var settings: SettingsStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("A profile remembers which readings the icon shows. Switch between them from the panel.")).bodyText().foregroundStyle(.token(.dim))
            ForEach($settings.choices.profiles) { $profile in
                let isUsed = profile.id == settings.profile.id
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        TextField(L("Profile name"), text: Binding { profile.title } set: { if $0 != profile.title { profile.name = $0 } })
                            .textFieldStyle(.plain).titleText()
                        Text(store.slots(for: style(profile)).map(\.title).formatted(.list(type: .and, width: .narrow).locale(settings.language.locale)))
                            .captionText()
                    }
                    if isUsed {
                        Text(L("In use")).bodyText(.semibold).foregroundStyle(.token(.dim))
                    } else {
                        TextButton(title: L("Use")) { settings.use(profile) }
                    }
                    IconButton(icon: .remove, label: L("Remove %@", profile.title)) { settings.remove(profile) }
                        .disabled(settings.choices.profiles.count == 1).opacity(settings.choices.profiles.count == 1 ? 0.3 : 1)
                }
                .padding(12)
                .lifted(radius: 15)
                .overlay {
                    if isUsed { RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(.token(.ink), lineWidth: 2) }
                }
            }
            TextButton(title: L("Add a profile")) { settings.addProfile() }
            Text(L("Changing a reading in Icon also changes the profile in use.")).captionText()
        }
    }

    private func style(_ profile: Profile) -> IconStyle {
        var style = settings.icon
        style.slots = profile.slots
        return style
    }
}

struct CaptureSettings: View {
    @Bindable var settings: SettingsStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            RowGroup {
                ForEach(ShortcutAction.allCases, id: \.self) { action in
                    Row(action.title, isFirst: action == .open) { ShortcutRecorder(action: action, settings: settings) }
                }
            }
            Text(L("Click a shortcut, then press new keys. Delete turns it off.")).captionText()
            RowGroup {
                Row(L("Look for private details after each capture"), note: L("Emails, phone numbers, cards and keys. Checked on this Mac."), isFirst: true) {
                    LabelledSwitch(label: L("Look for private details after each capture"), isOn: $settings.choices.findsPrivateDetails)
                }
            }
            Text(L("Capture asks for Screen Recording access the first time. The rest of Brewbar works without it."))
                .captionText().fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct ShortcutRecorder: View {
    let action: ShortcutAction
    let settings: SettingsStore
    @State private var monitor: Any?

    var body: some View {
        let title = settings.choices.shortcuts[action]?.title
        Button { monitor == nil ? start() : stop() } label: {
            Text(monitor != nil ? L("Press the keys") : title ?? L("Off")).bodyText(.medium).padding(.horizontal, 13).frame(minWidth: 80, minHeight: 32)
        }
        .buttonStyle(BrewButtonStyle(kind: monitor == nil ? .filled : .selected))
        .accessibilityLabel(L("Shortcut for %@", action.title)).accessibilityValue(title ?? L("Off"))
        .environment(\.layoutDirection, .leftToRight)
        .onDisappear(perform: stop)
    }

    private func start() {
        // The keys must reach us, not the shortcuts they may already belong to.
        settings.isRecordingShortcut = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 {
                stop()
            } else if let combo = KeyCombo(event: event) {
                // One set of keys, one action.
                for (other, used) in settings.choices.shortcuts where used == combo { settings.choices.shortcuts[other] = nil }
                settings.choices.shortcuts[action] = combo
                stop()
            } else if event.keyCode == 51 || event.keyCode == 117 {
                settings.choices.shortcuts[action] = nil
                stop()
            }
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        guard monitor != nil else { return }
        monitor = nil
        settings.isRecordingShortcut = false
    }
}

struct PrayerSettings: View {
    @Bindable var settings: SettingsStore
    @State private var isDenied = false

    var body: some View {
        let city = settings.choices.prayer.city.map(PrayerCity.named) ?? .nearby
        VStack(alignment: .leading, spacing: 12) {
            RowGroup {
                Row(L("City"), isFirst: true) {
                    Picker(L("City"), selection: Binding { city.id } set: { settings.choices.prayer.city = $0 }) {
                        ForEach(PrayerCity.all) { Text($0.title).tag($0.id) }
                    }
                    .labelsHidden().fixedSize()
                }
                ValueRow(title: L("Method"), value: city.method.title)
                Row(L("Asr time")) {
                    SegmentedChoice(label: L("Asr time"), options: [(false, L("Standard")), (true, L("Hanafi"))], selection: $settings.choices.prayer.hanafi)
                }
                Row(L("Hijri date")) {
                    SegmentedChoice(label: L("Hijri date"), options: [(-1, L("-1 day")), (0, L("As calculated")), (1, L("+1 day"))],
                                    selection: $settings.choices.prayer.hijriOffset)
                }
            }
            Text(L("Alerts")).bodyText(.semibold).accessibilityAddTraits(.isHeader)
            if isDenied { NotificationsDenied() }
            RowGroup {
                ForEach(Prayer.prayers) { prayer in
                    Row(prayer.title, isFirst: prayer == .fajr) {
                        adjuster(prayer)
                        LabelledSwitch(label: L("Alert for %@", prayer.title), isOn: Binding { settings.choices.prayer.alerts.contains(prayer) } set: {
                            settings.setAlert(prayer, isOn: $0) { isDenied = $0 }
                        })
                    }
                }
                Row(L("Also remind me 10 minutes before")) {
                    LabelledSwitch(label: L("Also remind me 10 minutes before"), isOn: $settings.choices.prayer.remindsBefore)
                }
            }
            Text(L("Alerts use the normal notification sound. Add minutes to match your mosque.")).captionText()
        }
    }

    private func adjuster(_ prayer: Prayer) -> some View {
        let minutes = settings.choices.prayer.adjust[prayer] ?? 0
        func change(_ step: Int) {
            let new = min(max(minutes + step, -30), 30)
            settings.choices.prayer.adjust[prayer] = new == 0 ? nil : new
        }
        return HStack(spacing: 2) {
            IconButton(icon: .minus, label: L("%@ one minute earlier", prayer.title)) { change(-1) }
            Text(L("%@ min", (minutes > 0 ? "+" : "") + "\(minutes)")).bodyText(.semibold).frame(minWidth: 56)
            IconButton(icon: .plus, label: L("%@ one minute later", prayer.title)) { change(1) }
        }
    }
}

struct ClaudeSettings: View {
    let status: ClaudeStatus
    @Bindable var settings: SettingsStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !status.isInstalled {
                Text(L("Claude Code is not on this Mac.")).bodyText().foregroundStyle(.token(.dim))
            } else if !status.isConnected {
                ConnectClaude(status: status)
            } else {
                RowGroup {
                    Row(L("Tell me when a session reaches"), isFirst: true) {
                        SegmentedChoice(label: L("Tell me when a session reaches"), options: [70.0, 80, 90].map { ($0, Format.percent($0)) },
                                        selection: $settings.choices.claudeLimit)
                    }
                    ValueRow(title: L("Reading on the icon"), value: L("Session, 5 hours"))
                    Row("Claude Code", note: L("Disconnect puts your own status line back.")) {
                        TextButton(title: L("Disconnect")) { status.disconnect() }
                    }
                }
                if let problem = status.problem { ClaudeProblem(problem: problem) }
            }
        }
    }
}
