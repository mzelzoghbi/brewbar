import SwiftUI

struct ReadingPage: View {
    let id: ReadingID
    let store: ReadingStore

    var body: some View {
        switch id {
        case .battery:
            if let info = store.battery { BatteryPage(info: info, health: store.batteryHealth) } else { missing }
        case .processor:
            if let info = store.processor { ProcessorPage(info: info, history: store.processorHistory) } else { missing }
        case .memory:
            if let info = store.memory { MemoryPage(info: info) } else { missing }
        case .storage:
            if let main = store.volumes.first { StoragePage(main: main, volumes: store.volumes) } else { missing }
        }
    }

    private var missing: some View {
        Text("macOS is not reporting this right now.").bodyText().foregroundStyle(.token(.dim))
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
                Text(headline).bodyText(.semibold).foregroundStyle(.token(headlineTint))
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
                Row("Low Power Mode", isFirst: true) {
                    Text(ProcessInfo.processInfo.isLowPowerModeEnabled ? "On" : "Off").bodyText(.semibold)
                    // Only System Settings may change this.
                    TextButton(title: "Change") {
                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension")!)
                    }
                    .accessibilityLabel("Change Low Power Mode in System Settings")
                }
                ValueRow(title: "Maximum capacity", value: health?.maximumCapacity ?? "–")
                if let cycles = info.cycles {
                    ValueRow(title: "Cycle count", value: info.designCycles.map { "\(cycles) of \($0)" } ?? "\(cycles)")
                }
                ValueRow(title: "Condition", value: health?.condition ?? "–")
            }
        }
    }
}

private struct MemoryPage: View {
    let info: MemoryInfo

    private var parts: [(name: String, bytes: UInt64, tint: Token)] {
        [("Apps", info.apps, .blue), ("Wired", info.wired, .plum), ("Compressed", info.compressed, .teal),
         ("Cached", info.cached, .gold)]
    }

    private var pressure: (String, Token) {
        switch info.pressure {
        case .low: ("Pressure is low", .green)
        case .high: ("Pressure is high", .gold)
        case .critical: ("Memory is running out", .red)
        }
    }

    var body: some View {
        VStack(spacing: 10) {
            PageHeader(number: Format.percent(info.percent), headline: pressure.0, headlineTint: pressure.1,
                       detail: String(format: "%.1f of %.0f GB used", Double(info.used) / 1_073_741_824,
                                      Double(info.total) / 1_073_741_824))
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
                ForEach(parts + [("Swap", info.swap, .dim)], id: \.name) { part in
                    Row(title: part.name, isFirst: part.name == "Apps") {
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

    private var heat: (String, Token) {
        switch info.heat {
        case .cool: ("Running cool", .green)
        case .warm: ("Getting warm", .gold)
        case .hot: ("Running hot", .red)
        }
    }

    var body: some View {
        VStack(spacing: 10) {
            PageHeader(number: Format.percent(info.percent), headline: heat.0, headlineTint: heat.1, detail: "\(info.cores) cores")
            Sparkline(values: history, tint: .plum)
            HStack(alignment: .top) {
                ForEach(Array(zip(["Load, 1 min", "5 min", "15 min"], info.load)), id: \.0) { title, value in
                    stat(title, String(format: "%.2f", value))
                }
                stat("Uptime", Format.uptime(info.uptime))
            }
        }
    }

    private func stat(_ title: String, _ value: String) -> some View {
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

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("\(Format.disk(main.free)) free").cardNumber()
                Spacer()
                Text("of \(Format.disk(main.total))").bodyText().foregroundStyle(.token(.dim))
            }
            .accessibilityElement(children: .combine)
            MeterBar(fraction: main.usedPercent / 100, tint: .gold)
            RowGroup {
                ForEach(volumes) { volume in
                    Row(title: volume.name, isFirst: volume.id == main.id) {
                        LineIconView(icon: .storage)
                    } trailing: {
                        Text(Format.disk(volume.free)).bodyText(.semibold)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}
