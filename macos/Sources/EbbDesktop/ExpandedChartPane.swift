import EbbCore
import SwiftUI

struct ExpandedChartPane: View {
    @ObservedObject var store: EbbStore
    let chart: WorkspaceChart

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(chart.title).font(.system(size: 18, weight: .semibold))
                    if chart != .explorer {
                        Text(DiskFormat.locationName(store.status?.last?.root ?? ""))
                            .font(.system(size: 13)).foregroundStyle(EbbTheme.muted).lineLimit(1)
                            .help(store.status?.last?.root ?? "")
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
                Button { store.expandedChart = nil } label: {
                    Label("Restore layout", systemImage: "arrow.down.right.and.arrow.up.left").font(.system(size: 13, weight: .medium))
                }.keyboardShortcut(.cancelAction).help("Restore layout · Esc")
            }
            plot.frame(maxWidth: .infinity, maxHeight: .infinity)
        }.padding(18).frame(maxWidth: .infinity, maxHeight: .infinity).background(EbbTheme.paper)
            .onExitCommand { store.expandedChart = nil }
            .accessibilityElement(children: .contain).accessibilityLabel("Expanded \(chart.title.lowercased())")
    }

    @ViewBuilder private var plot: some View {
        switch chart {
        case .explorer: ExpandedExplorerChart(store: store)
        case .overviewMap:
            if let snapshot = store.status?.last { DashboardMapView(store: store, snapshot: snapshot, expanded: true) }
        case .capacity:
            if let disk = store.volume, let snapshot = store.status?.last { DashboardStorageView(store: store, disk: disk, snapshot: snapshot, expanded: true) }
        case .ages: AgeChartView(buckets: store.ages?.buckets ?? [], expanded: true)
        case .categories:
            WorkspaceScrollView { DashboardCategoriesView(store: store, expanded: true) }
        case .history: ExpandedHistoryChart(store: store)
        case .sources:
            if let graph = store.sources {
                GeometryReader { geometry in
                    WorkspaceScrollView {
                        SourceFlowView(graph: graph) { path in Task { await store.showFolderContents(path) } }
                            .frame(height: max(geometry.size.height - 36, CGFloat((0..<3).map { column in graph.nodes.filter { $0.column == column }.count }.max() ?? 1) * 64 + 50))
                            .padding(18)
                    }.background(EbbTheme.panel, in: RoundedRectangle(cornerRadius: 13))
                }
            }
        }
    }
}
