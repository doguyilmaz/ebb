import EbbCore
import SwiftUI

struct ExplorerChartSurface: View {
    @ObservedObject var store: EbbStore
    let root: DiskNode
    let mode: ExplorerMode
    let unique: Bool
    let age: Bool
    var escape: (() -> Void)? = nil
    private var now: Double { DiskFormat.timestamp(store.status?.last?.time) }
    private var atRoot: Bool { store.path == store.status?.last?.root }

    var body: some View {
        VStack(spacing: 14) {
            Group {
                switch mode {
                case .sunburst:
                    SunburstChart(root: root, base: store.path, unique: unique, age: age, now: now, canGoUp: !atRoot, open: open, select: store.togglePath, inspect: inspect, escape: escape)
                case .treemap:
                    DiskTreemapView(root: root, base: store.path, unique: unique, age: age, now: now, open: open, select: store.togglePath, inspect: inspect, escape: escape)
                case .icicle:
                    IcicleChart(root: root, base: store.path, unique: unique, age: age, now: now, open: open, select: store.togglePath, inspect: inspect, escape: escape)
                default: EmptyView()
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack(spacing: 6) {
                if age {
                    Circle().fill(EbbTheme.ageColor(modified: Int64(now), now: now)).frame(width: 6, height: 6)
                    Text("Recent")
                    LinearGradient(colors: [EbbTheme.ageColor(modified: Int64(now), now: now), EbbTheme.ageColor(modified: Int64(now - 731 * 86_400), now: now)], startPoint: .leading, endPoint: .trailing).frame(width: 65, height: 4).clipShape(Capsule())
                    Text("2+ years")
                } else {
                    Image(systemName: "cursorarrow.rays")
                    Text(mode == .sunburst ? "Click to explore · Center goes back · Right-click for actions" : "Click to explore · Right-click for actions")
                }
                Spacer()
                Text(unique ? "Unique bytes" : "Allocated bytes")
            }.font(.system(size: 10)).foregroundStyle(EbbTheme.muted)
        }
    }

    private func open(_ path: String) { Task { await store.openFolder(path) } }
    private func inspect(_ path: String) { store.exploreState.inspectedPath = path }
}
