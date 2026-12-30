import SwiftUI

struct ReadingPage: View {
    let id: ReadingID
    let store: ReadingStore
    let settings: SettingsStore
    let location: LocationAccess
    let sampler: Sampler
    let openSettings: (SettingsTab?) -> Void

    var body: some View {
        switch id {
        case .claude: ClaudePage(status: store.claude, now: store.minute, limit: settings.choices.claudeLimit)
        case .prayer:
            if let info = store.prayer { PrayerPage(info: info, settings: settings, openSettings: openSettings) } else { missing }
        case .awake: CaffeinePage(caffeine: store.caffeine, now: store.minute)
        case .wifi:
            if let info = store.wifi { WifiPage(info: info, location: location, sampler: sampler) } else { missing }
        case .bluetooth:
            if let info = store.bluetooth { BluetoothPage(info: info) } else { missing }
        case .sound:
            if let info = store.sound { SoundPage(info: info) } else { missing }
        case .network:
            if let info = store.network {
                NetworkPage(info: info, history: store.networkHistory, connection: store.connection, tester: store.speedTester)
            } else { missing }
        case .battery:
            if let info = store.battery { BatteryPage(info: info, health: store.batteryHealth) } else { missing }
        case .processor:
            if let info = store.processor { ProcessorPage(info: info, history: store.processorHistory) } else { missing }
        case .memory:
            if let info = store.memory { MemoryPage(info: info) } else { missing }
        case .storage:
            if let main = store.volumes.first { StoragePage(main: main, volumes: store.volumes, activity: store.disk) } else { missing }
        }
    }

    private var missing: some View {
        Text(L("macOS is not reporting this right now.")).bodyText().foregroundStyle(.token(.dim))
    }
}

/// The big number on the left and what it means on the right.
private struct PageHeader: View {
    let number: String
    let headline: String
    var headlineTint = Token.ink
    let detail: String

    var body: some View {
        HStack {
            Text(number).hugeNumber()
            Spacer()
            VStack(alignment: .trailing, spacing: 1) {
                Text(headline).bodyText(.semibold).foregroundStyle(headlineTint.textColor)
                Text(detail).captionText()
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct BatteryPage: View {
    let info: BatteryInfo
    let health: BatteryHealth?

    var body: some View {
        VStack(spacing: 10) {
            PageHeader(number: Format.percent(info.percent), headline: info.headline, detail: info.detail)
            MeterBar(fraction: info.percent / 100, tint: info.percent <= 10 && info.power == .battery ? .red : .green)
            RowGroup {
                Row(L("Low Power Mode"), isFirst: true) {
                    Text(ProcessInfo.processInfo.isLowPowerModeEnabled ? L("On") : L("Off")).bodyText(.semibold)
                    // Only System Settings may change this.
                    TextButton(title: L("Change")) { SystemSettings.battery.open() }
                    .accessibilityLabel(L("Change Low Power Mode in System Settings"))
                }
                ValueRow(title: L("Maximum capacity"), value: health?.maximumCapacity ?? "–")
                if let cycles = info.cycles {
                    ValueRow(title: L("Cycle count"), value: info.designCycles.map { L("%@ of %@", "\(cycles)", "\($0)") } ?? "\(cycles)")
                }
                ValueRow(title: L("Condition"), value: health?.condition.map { L($0) } ?? "–")
            }
        }
    }
}

private struct MemoryPage: View {
    let info: MemoryInfo

    private var parts: [(name: String, bytes: UInt64, tint: Token)] {
        [(L("Apps"), info.apps, .blue), (L("Wired"), info.wired, .plum), (L("Compressed"), info.compressed, .teal),
         (L("Cached"), info.cached, .gold)]
    }

    private var pressure: (String, Token) {
        switch info.pressure {
        case .low: (L("Pressure is low"), .green)
        case .high: (L("Pressure is high"), .gold)
        case .critical: (L("Memory is running out"), .red)
        }
    }

    var body: some View {
        VStack(spacing: 10) {
            PageHeader(number: Format.percent(info.percent), headline: pressure.0, headlineTint: pressure.1,
                       detail: L("%@ of %@", Format.memory(info.used), Format.memory(info.total, digits: 0)))
            GeometryReader { proxy in
                HStack(spacing: 2) {
                    ForEach(parts, id: \.name) { part in
                        Rectangle().fill(.token(part.tint))
                            .frame(width: max(0, (proxy.size.width - 8) * Double(part.bytes) / Double(max(info.total, 1))))
                    }
                    Rectangle().fill(.token(.fillStrong))
                }
            }
            .frame(height: 12)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .accessibilityHidden(true)
            RowGroup {
                ForEach(parts + [(L("Swap"), info.swap, .dim)], id: \.name) { part in
                    Row(title: part.name, isFirst: part.name == parts[0].name) {
                        RoundedRectangle(cornerRadius: 3).fill(.token(part.tint)).frame(width: 9, height: 9)
                            .accessibilityHidden(true)
                    } trailing: {
                        Text(Format.memory(part.bytes)).bodyText(.semibold)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

private struct ProcessorPage: View {
    let info: ProcessorInfo
    let history: [Double]

    private var tint: Token {
        switch info.heat {
        case .cool: .green
        case .warm: .gold
        case .hot: .red
        }
    }

    var body: some View {
        VStack(spacing: 10) {
            PageHeader(number: Format.percent(info.percent), headline: info.heat.title, headlineTint: tint, detail: L("Cores: %@", "\(info.cores)"))
            Sparkline(values: history, tint: .plum)
            HStack(alignment: .top) {
                ForEach(Array(zip([L("Load, 1 min"), L("5 min"), L("15 min")], info.load)), id: \.0) { title, value in
                    StatText(title: title, value: Format.number(value, digits: 2))
                }
                StatText(title: L("Uptime"), value: Format.uptime(info.uptime))
            }
        }
    }
}

struct StatText: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).captionText()
            Text(value).smallStat()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct StoragePage: View {
    let main: VolumeInfo
    let volumes: [VolumeInfo]
    let activity: DiskActivity?
    @State private var problem: String?

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text(L("%@ free", Format.disk(main.free))).cardNumber()
                Spacer()
                Text(L("of %@", Format.disk(main.total))).bodyText().foregroundStyle(.token(.dim))
            }
            .accessibilityElement(children: .combine)
            MeterBar(fraction: main.usedPercent / 100, tint: .gold)
            HStack {
                StatText(title: L("Reading"), value: activity.map { Format.rate($0.reading) } ?? "–")
                StatText(title: L("Writing"), value: activity.map { Format.rate($0.writing) } ?? "–")
            }
            RowGroup {
                ForEach(volumes) { volume in
                    Row(title: volume.name, isFirst: volume.id == main.id) {
                        LineIconView(icon: .storage)
                    } trailing: {
                        Text(Format.disk(volume.free)).bodyText(.semibold)
                        if volume.canEject {
                            IconButton(icon: .eject, label: L("Eject %@", volume.name)) {
                                Task { problem = await volume.eject() }
                            }
                        }
                    }
                }
            }
            if let problem { Text(problem).captionText().fixedSize(horizontal: false, vertical: true) }
        }
    }
}

/// A wide quiet button at the end of a page, for what only System Settings may do.
private struct SettingsLink: View {
    let title: String
    let page: SystemSettings

    var body: some View {
        Button { page.open() } label: {
            Text(title).bodyText(.medium).frame(maxWidth: .infinity, minHeight: 32)
        }
        .buttonStyle(BrewButtonStyle())
    }
}

private struct WifiPage: View {
    let info: WifiInfo
    let location: LocationAccess
    let sampler: Sampler
    @State private var nearby: [NearbyNetwork]?
    @State private var problem = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(info.headline).cardNumber().lineLimit(1).minimumScaleFactor(0.6)
                    if !info.detail.isEmpty { Text(info.detail).captionText() }
                    if problem { Text(L("macOS did not allow this.")).captionText() }
                }
                Spacer()
                LabelledSwitch(label: L("Wi-Fi"), isOn: Binding { info.isOn } set: { isOn in
                    problem = (try? WifiInfo.setPower(isOn)) == nil
                    sampler.readWifi()
                })
            }
            if info.isOn {
                if location.isAllowed { networks } else { askForNames }
            }
            SettingsLink(title: L("Wi-Fi settings"), page: .wifi)
        }
        .task(id: info.isOn && location.isAllowed) {
            guard info.isOn, location.isAllowed else { return }
            sampler.readWifi()
            let found = await NearbyNetwork.scan()
            if !Task.isCancelled { nearby = found }
        }
    }

    @ViewBuilder private var networks: some View {
        let others = (nearby ?? []).filter { $0.name != info.name }.prefix(6)
        if nearby == nil {
            Text(L("Looking for networks…")).bodyText().foregroundStyle(.token(.dim))
        } else if !others.isEmpty {
            RowGroup {
                ForEach(Array(others)) { network in
                    Row(title: network.name, isFirst: network == others.first) {
                        LineIconView(icon: .wifi)
                    } trailing: {
                        Text(WifiInfo.strengthText(signal: network.signal)).bodyText().foregroundStyle(.token(.dim))
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private var askForNames: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("macOS shows network names only to apps with Location access. Your location stays on this Mac."))
                .bodyText().fixedSize(horizontal: false, vertical: true)
            TextButton(title: L("Show network names")) { location.request() }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .lifted(radius: 14)
    }
}

private struct BluetoothPage: View {
    let info: BluetoothInfo

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(!info.isOn ? L("Bluetooth is off") : info.devices.isEmpty ? L("No devices connected") : L("Connected"))
                .cardNumber()
            if !info.devices.isEmpty {
                RowGroup {
                    ForEach(info.devices) { device in
                        Row(title: device.name, note: device.isLow ? L("Running low") : nil, isFirst: device == info.devices.first) {
                            EmptyView()
                        } trailing: {
                            if let battery = device.battery {
                                MeterBar(fraction: Double(battery) / 100, tint: device.isLow ? .red : .green).frame(width: 70)
                                Text(Format.percent(Double(battery))).bodyText(.semibold).frame(minWidth: 36, alignment: .trailing)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            SettingsLink(title: L("Bluetooth settings"), page: .bluetooth)
        }
    }
}

private struct SoundPage: View {
    let info: SoundInfo

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(info.valueText).hugeNumber()
                Spacer()
                if info.isMicrophoneInUse {
                    HStack(spacing: 6) {
                        LineIconView(icon: .microphone)
                        Text(L("Microphone in use")).bodyText(.semibold)
                    }
                    .foregroundStyle(Token.gold.textColor)
                    .accessibilityElement(children: .combine)
                }
            }
            VolumeSlider(sound: info)
            RowGroup {
                picker(L("Play through"), info.outputs, info.output, isFirst: true, SoundSystem.setOutput)
                picker(L("Listen with"), info.inputs, info.input, isFirst: false, SoundSystem.setInput)
            }
        }
    }

    private func picker(_ title: String, _ devices: [AudioDevice], _ current: AudioDevice?, isFirst: Bool,
                        _ choose: @escaping (UInt32) -> Void) -> some View {
        Row(title, isFirst: isFirst) {
            if devices.isEmpty {
                Text(L("None")).bodyText().foregroundStyle(.token(.dim))
            } else {
                Picker(title, selection: Binding { current?.id ?? 0 } set: { choose($0) }) {
                    ForEach(devices) { Text($0.name).tag($0.id) }
                }
                .labelsHidden().frame(maxWidth: 200, alignment: .trailing)
            }
        }
    }
}

private struct NetworkPage: View {
    let info: NetworkInfo
    let history: [Double]
    let connection: Connection?
    let tester: SpeedTester
    @State private var delay: Double?

    var body: some View {
        VStack(spacing: 10) {
            HStack(alignment: .top) {
                speed(L("Download"), info.down)
                speed(L("Upload"), info.up)
            }
            Sparkline(values: history, tint: .teal, floor: 100_000)
            RowGroup {
                ValueRow(title: L("Connection"), value: connection?.title ?? "–", isFirst: true)
                ValueRow(title: L("Address"), value: connection?.address ?? "–")
                ValueRow(title: L("Internet answers in"), value: delay.map(Format.milliseconds) ?? "–")
            }
            speedTest
            SettingsLink(title: L("Network settings"), page: .network)
        }
        .task {
            while !Task.isCancelled {
                delay = await InternetDelay.measure()
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }

    @ViewBuilder private var speedTest: some View {
        if case .done(let result) = tester.state {
            HStack {
                StatText(title: L("Download"), value: Format.megabits(result.down))
                StatText(title: L("Upload"), value: Format.megabits(result.up))
                StatText(title: L("Delay"), value: result.delay.map(Format.milliseconds) ?? "–")
            }
            .padding(12).lifted(radius: 14)
        }
        Button { tester.run() } label: {
            Text(tester.state == .running ? L("Testing…") : L("Run speed test")).bodyText(.medium).frame(maxWidth: .infinity, minHeight: 32)
        }
        .buttonStyle(BrewButtonStyle(kind: .selected))
        .disabled(tester.state == .running).opacity(tester.state == .running ? 0.6 : 1)
        Text(tester.state == .failed ? L("The test did not finish. Check your connection and try again.")
            : L("Takes about 20 seconds and uses real data.")).captionText().frame(maxWidth: .infinity, alignment: .leading)
    }

    private func speed(_ title: String, _ value: Double) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).captionText()
            Text(Format.rate(value)).cardNumber()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
