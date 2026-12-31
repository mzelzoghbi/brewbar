import SwiftUI

struct CaffeinePage: View {
    let caffeine: Caffeine
    let now: Date
    @State private var problem = false

    private func title(_ duration: TimeInterval) -> String { Format.duration(minutes: Int(duration / 60)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(caffeine.valueText(now: now)).hugeNumber()
                    Text(caffeine.isOn ? L("Screen and Mac stay awake") : L("Your Mac sleeps as normal")).bodyText().foregroundStyle(.token(.dim))
                }
                .accessibilityElement(children: .combine)
                Spacer()
                LineIconView(icon: .awake, size: 28).foregroundStyle(caffeine.isOn ? Token.gold.textColor : .token(.dim))
            }
            WrapLayout(spacing: 6) {
                ForEach(Caffeine.choices, id: \.self) { duration in
                    TextButton(title: title(duration)) { problem = !caffeine.start(for: duration) }
                        .accessibilityLabel(L("Stay awake for %@", title(duration)))
                }
                TextButton(title: L("Until I stop it")) { problem = !caffeine.start(for: nil) }
                if caffeine.isOn { TextButton(title: L("Turn off"), isSelected: true) { caffeine.stop() } }
            }
            Text(problem ? L("macOS did not allow this.") : L("Closing the lid still puts a MacBook to sleep.")).bodyText().foregroundStyle(.token(.dim))
        }
    }
}

// MARK: - Prayer

struct PrayerPage: View {
    let info: PrayerInfo
    @Bindable var settings: SettingsStore
    let openSettings: (SettingsTab?) -> Void
    @State private var isDenied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("%@ in", Language.current == .arabic ? info.next.title : "\(info.next.title) \(info.next.arabicTitle)"))
                        .bodyText().foregroundStyle(.token(.dim))
                    Text(info.remaining).hugeNumber()
                }
                .accessibilityElement(children: .combine)
                Spacer()
                VStack(alignment: .trailing, spacing: 1) {
                    Text(info.city.title).bodyText(.semibold)
                    Text(info.hijri(offset: settings.choices.prayer.hijriOffset)).captionText()
                }
                .accessibilityElement(children: .combine)
            }
            SunPath(info: info)
            VStack(spacing: 0) {
                ForEach(Prayer.allCases) { row($0) }
            }
            .padding(5)
            .lifted(radius: 14)
            if isDenied { NotificationsDenied() }
            Button { openSettings(.prayer) } label: {
                Text(L("City and alerts")).bodyText(.medium).frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(BrewButtonStyle())
        }
    }

    private func row(_ prayer: Prayer) -> some View {
        let isNext = prayer == info.next
        return HStack(spacing: 10) {
            Text(prayer.title).bodyText(isNext ? .semibold : .regular)
            Spacer()
            if Language.current != .arabic { Text(prayer.arabicTitle).bodyText().foregroundStyle(.token(.dim)) }
            Text(info.clock(info.today[prayer])).bodyText(.semibold).frame(minWidth: 74, alignment: .trailing)
            if prayer == .sunrise {
                Color.clear.frame(width: 32, height: 32)
            } else {
                AlertButton(prayer: prayer, settings: settings, isDenied: $isDenied)
            }
        }
        .padding(.horizontal, 8).frame(minHeight: 36)
        .background(.token(isNext ? .fillStrong : .lift).opacity(isNext ? 1 : 0), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
}

private struct AlertButton: View {
    let prayer: Prayer
    let settings: SettingsStore
    @Binding var isDenied: Bool

    var body: some View {
        let isOn = settings.choices.prayer.alerts.contains(prayer)
        Button { settings.setAlert(prayer, isOn: !isOn, denied: { isDenied = $0 }) } label: {
            LineIconView(icon: .bell).opacity(isOn ? 1 : 0.35).frame(width: 32, height: 32)
        }
        .buttonStyle(BrewButtonStyle(kind: .plain))
        .accessibilityLabel(L("Alert for %@", prayer.title)).accessibilityAddTraits(isOn ? .isSelected : []).help(L("Alert for %@", prayer.title))
    }
}

extension SettingsStore {
    /// Turning the first alert on is when macOS asks about notifications.
    func setAlert(_ prayer: Prayer, isOn: Bool, denied: @escaping @MainActor (Bool) -> Void) {
        guard isOn else {
            choices.prayer.alerts.remove(prayer)
            return
        }
        Task {
            let isAllowed = await PrayerAlerts.requestPermission()
            if isAllowed { choices.prayer.alerts.insert(prayer) }
            denied(!isAllowed)
        }
    }
}

struct NotificationsDenied: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("Notifications are off for Brewbar. Turn them on in System Settings to get alerts.")).bodyText().fixedSize(horizontal: false, vertical: true)
            TextButton(title: L("Open System Settings")) { SystemSettings.notifications.open() }
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading).lifted(radius: 14)
    }
}

/// The sun over the day, with a dot for each prayer. Time runs left to right in every language.
struct SunPath: View {
    let info: PrayerInfo
    /// The sun's glow is this wide.
    private static let margin: CGFloat = 14

    private func hours(_ date: Date) -> Double {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = info.city.timeZone
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60
    }

    var body: some View {
        let noon = hours(info.today[.dhuhr]), now = hours(info.now)
        Canvas { context, full in
            // The canvas is larger than its place, so the sun is whole at midnight too.
            context.translateBy(x: Self.margin, y: Self.margin)
            let size = CGSize(width: full.width - Self.margin * 2, height: full.height - Self.margin * 2)
            func y(_ hour: Double) -> CGFloat { size.height * 0.52 - cos((hour - noon) / 12 * .pi) * size.height * 0.4 }
            func point(_ hour: Double) -> CGPoint { CGPoint(x: hour / 24 * size.width, y: y(hour)) }
            func curve(to end: Double) -> Path {
                Path { path in
                    path.move(to: point(0))
                    for step in stride(from: 0.25, through: end, by: 0.25) { path.addLine(to: point(step)) }
                    path.addLine(to: point(end))
                }
            }
            let horizon = y(hours(info.today[.sunrise]))
            context.stroke(curve(to: 24), with: .color(.token(.ink).opacity(0.25)), lineWidth: 2)
            context.stroke(curve(to: now), with: .color(.token(.teal)), lineWidth: 3)
            context.stroke(Path { $0.move(to: CGPoint(x: 0, y: horizon)); $0.addLine(to: CGPoint(x: size.width, y: horizon)) },
                           with: .color(.token(.ink).opacity(0.3)), style: StrokeStyle(lineWidth: 1, dash: [2, 5]))
            func dot(_ hour: Double, _ radius: CGFloat, _ color: Color) {
                let center = point(hour)
                context.fill(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)), with: .color(color))
            }
            for prayer in Prayer.prayers {
                let isNext = prayer == info.next
                dot(hours(info.today[prayer]), isNext ? 6 : 4, isNext ? .token(.teal) : .token(.ink).opacity(0.6))
            }
            dot(now, 14, .token(.gold).opacity(0.25))
            dot(now, 9, .token(.gold))
        }
        .padding(-Self.margin)
        .frame(height: 112)
        .accessibilityHidden(true)
    }
}

// MARK: - Claude

struct ClaudePage: View {
    let status: ClaudeStatus
    let now: Date
    let limit: Double
    @State private var history: ClaudeHistory?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !status.isConnected {
                ConnectClaude(status: status)
            } else if let usage = status.usage {
                if let age = usage.age(now: now) {
                    Text("\(age). \(L("Numbers move while you use Claude Code."))").bodyText().foregroundStyle(.token(.dim)).fixedSize(horizontal: false, vertical: true)
                }
                HStack(alignment: .top, spacing: 16) {
                    window(L("Session, 5 hours"), usage.session)
                    window(L("Week, all models"), usage.week)
                }
                if let pace = usage.pace(now: now) { card(pace) }
                if let history { tokens(history) }
            } else {
                Text(L("Waiting for Claude Code")).cardNumber()
                Text(L("Send Claude Code a message. The numbers arrive with its first reply. They need a Pro or Max plan."))
                    .bodyText().foregroundStyle(.token(.dim)).fixedSize(horizontal: false, vertical: true)
            }
        }
        .task(id: status.isConnected) { history = await status.readHistory() }
    }

    private func window(_ title: String, _ window: ClaudeUsage.Window?) -> some View {
        let percent = ClaudeUsage.percent(window, now: now)
        return VStack(alignment: .leading, spacing: 6) {
            Text(title).bodyText().foregroundStyle(.token(.dim))
            Text(percent.map(Format.percent) ?? "–").hugeNumber()
            MeterBar(fraction: (percent ?? 0) / 100, tint: (percent ?? 0) >= 95 ? .red : .coral)
            Text(window.map { ClaudeUsage.resetText($0, now: now) } ?? L("Not reported")).captionText().fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func card(_ pace: ClaudeUsage.Pace) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            switch pace {
            case .endsAt(let percent):
                Text(L("At this pace you finish the session at %@", Format.percent(percent))).bodyText(.semibold)
                Text(L("Brewbar tells you at %@.", Format.percent(limit))).bodyText().foregroundStyle(.token(.dim))
            case .runsOut(let date):
                Text(L("At this pace the session runs out at %@", Format.time(date))).bodyText(.semibold).foregroundStyle(Token.red.textColor)
                if let session = status.usage?.session {
                    Text(ClaudeUsage.resetText(session, now: now)).bodyText().foregroundStyle(.token(.dim))
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(12).frame(maxWidth: .infinity, alignment: .leading).lifted(radius: 15)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func tokens(_ history: ClaudeHistory) -> some View {
        let most = history.days.map(\.tokens).max() ?? 1
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(L("Tokens, last 7 days")).bodyText(.semibold)
                Spacer()
                Text(Format.tokens(history.total)).bodyText(.semibold)
            }
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(history.days) { day in
                    VStack(spacing: 4) {
                        Text(day.tokens > 0 ? Format.tokens(day.tokens) : "").captionText().lineLimit(1).minimumScaleFactor(0.7)
                        RoundedRectangle(cornerRadius: 4).fill(.token(.coral)).frame(height: max(2, 54 * day.tokens / most))
                        Text(day.date, format: .dateTime.weekday(.narrow)).captionText()
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(12).lifted(radius: 15)
        .accessibilityElement(children: .combine)
        RowGroup {
            ForEach(history.models.prefix(4)) { model in
                Row(title: model.name, isFirst: model.id == history.models.first?.id) { EmptyView() } trailing: {
                    MeterBar(fraction: model.tokens / history.total, tint: .coral).frame(width: 110)
                    Text(Format.tokens(model.tokens)).bodyText(.semibold).frame(minWidth: 44, alignment: .trailing)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// Says exactly what will change before anything does.
struct ConnectClaude: View {
    let status: ClaudeStatus

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("See your Claude limits here")).cardNumber().fixedSize(horizontal: false, vertical: true)
            quiet(L("Brewbar can show how much of your session and week is used, and when they reset."))
            VStack(alignment: .leading, spacing: 6) {
                Text(L("What changes")).bodyText(.semibold)
                quiet(L("One line in %@. Your own status line keeps working and looks the same.", (status.link.settingsFile.path(percentEncoded: false) as NSString).abbreviatingWithTildeInPath))
                Text(verbatim: "\"statusLine\": { \"command\": \"\((status.link.command as NSString).replacingOccurrences(of: NSHomeDirectory(), with: "~"))\" }")
                    .font(.system(size: 12, design: .monospaced)).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    .environment(\.layoutDirection, .leftToRight)
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading).lifted(radius: 15)
            if let problem = status.problem { ClaudeProblem(problem: problem) }
            Button { status.connect() } label: { Text(L("Connect")).bodyText(.medium).frame(maxWidth: .infinity, minHeight: 32) }
                .buttonStyle(BrewButtonStyle(kind: .selected))
            Text(L("Only the two percentages and their reset times are saved, on this Mac. Never your conversations or your login."))
                .captionText().fixedSize(horizontal: false, vertical: true)
        }
    }

    private func quiet(_ text: String) -> some View {
        Text(text).bodyText().foregroundStyle(.token(.dim)).fixedSize(horizontal: false, vertical: true)
    }
}

struct ClaudeProblem: View {
    let problem: ClaudeLink.Problem

    private var text: String {
        switch problem {
        case .unreadable: L("Your Claude settings file could not be read safely, so nothing was changed.")
        case .changedSince: L("Your status line was changed after connecting, so Brewbar left it alone.")
        case .cannotWrite: L("Your Claude settings file could not be saved, so nothing was changed.")
        }
    }

    var body: some View {
        Text(text).bodyText().foregroundStyle(Token.red.textColor).fixedSize(horizontal: false, vertical: true)
    }
}
