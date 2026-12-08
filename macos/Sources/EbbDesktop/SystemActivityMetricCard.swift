import EbbRuntime
import SwiftUI

struct SystemActivityMetricCard: View {
    let metric: SystemActivityMetric
    let snapshot: SystemActivitySnapshot?
    let points: [SystemActivityPoint]
    let phase: SystemActivityPhase
    var expanded = false
    let toggleExpansion: () -> Void
    @State private var showingMemory = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: metric.symbol).foregroundStyle(metric.color).accessibilityHidden(true)
                Text(metric.title).font(EbbTheme.heading).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 4)
                if expanded { expansionButton.keyboardShortcut(.cancelAction) }
                else { expansionButton }
            }
            values.frame(maxWidth: expanded ? 360 : .infinity, alignment: .leading).frame(height: 63, alignment: .topLeading)
            SystemActivitySparkline(points: points, metric: metric, expanded: expanded)
                .frame(maxHeight: .infinity, alignment: .center)
            HStack(spacing: 8) {
                Text(scale).lineLimit(1)
                Spacer(minLength: 0)
                Text(duration).lineLimit(1)
                if metric == .memory, snapshot?.memory != nil {
                    Button { showingMemory.toggle() } label: { Image(systemName: "info.circle") }
                        .buttonStyle(.borderless).help("Memory breakdown")
                        .accessibilityLabel("Show memory breakdown")
                        .popover(isPresented: $showingMemory) {
                            if let memory = snapshot?.memory { SystemActivityMemoryGuide(memory: memory) }
                        }
                }
            }.font(.system(size: 12)).foregroundStyle(EbbTheme.muted).frame(height: 16)
        }.padding(expanded ? 24 : 18).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var expansionButton: some View {
        Button(action: toggleExpansion) {
            Image(systemName: expanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
        }.buttonStyle(.borderless)
            .accessibilityLabel(expanded ? "Restore activity overview" : "Expand \(metric.title) chart")
            .help(expanded ? "Back to overview · Esc" : "Expand chart in this pane")
    }

    @ViewBuilder private var values: some View {
        switch metric {
        case .cpu:
            VStack(alignment: .leading, spacing: 3) {
                Text(SystemActivityFormat.percent(snapshot?.cpuUsage)).font(EbbTheme.display).monospacedDigit()
                Text(snapshot?.cpuUsage == nil ? missingCaption(available: snapshot?.cpuCounterAvailable == true) : "of total CPU capacity")
                    .font(.system(size: 12)).foregroundStyle(EbbTheme.muted).lineLimit(1)
            }
        case .memory:
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(snapshot?.memory.map { SystemActivityFormat.memory($0.inUse) } ?? "—")
                        .font(EbbTheme.display).monospacedDigit().lineLimit(1)
                    if snapshot?.memory != nil { Text("in use").font(.system(size: 12)).foregroundStyle(EbbTheme.muted).fixedSize() }
                }.accessibilityElement(children: .combine)
                if let memory = snapshot?.memory { SystemActivityPressureLabel(pressure: memory.pressure) }
                else { Text(missingCaption(available: false)).font(.system(size: 12)).foregroundStyle(EbbTheme.muted).lineLimit(1) }
            }
        case .disk: rates(snapshot?.diskRate, first: "Read", second: "Write", source: nil)
        case .network: rates(snapshot?.networkRate, first: "Down", second: "Up", source: snapshot?.networkName)
        }
    }

    private func rates(_ rate: SystemActivityRate?, first: String, second: String, source: String?) -> some View {
        let available = metric == .disk ? snapshot?.diskCountersAvailable == true : source != nil
        let caption = rate == nil ? missingCaption(available: available) : source
        return VStack(alignment: .leading, spacing: 4) {
            rateRow(first, value: rate?.read, color: metric.color)
            rateRow(second, value: rate?.write, color: metric.secondaryColor)
            if let caption {
                Text(caption).font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
                    .lineLimit(1).truncationMode(.middle).help(caption)
            }
        }
    }

    private func rateRow(_ label: String, value: Double?, color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 5, height: 5).accessibilityHidden(true)
                Text(label).font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
            }
            Spacer(minLength: 2)
            Text(SystemActivityFormat.rate(value)).font(EbbTheme.heading.weight(.medium)).monospacedDigit().lineLimit(1)
        }
    }

    private var scale: String {
        if metric == .memory, let memory = snapshot?.memory, memory.total > 0 { return "0–\(SystemActivityFormat.memory(memory.total))" }
        if metric == .cpu || metric == .memory { return "0–100%" }
        guard points.contains(where: { metric.values($0).0 != nil || metric.values($0).1 != nil }) else { return "" }
        return "0–\(SystemActivityFormat.rate(metric.upperBound(points)))"
    }

    private var duration: String {
        guard let first = points.first?.uptime, let last = points.last?.uptime, last > first else { return "" }
        return "\(Int(last - first))s"
    }

    private func missingCaption(available: Bool) -> String {
        if snapshot == nil, phase == .loading { return "Waiting for first reading" }
        return available ? "Waiting for another reading" : "Reading unavailable"
    }
}
