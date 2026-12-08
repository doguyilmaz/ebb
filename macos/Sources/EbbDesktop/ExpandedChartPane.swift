import EbbCore
import SwiftUI

struct ExpandedChartPane: View {
    @ObservedObject var store: EbbStore
    let chart: WorkspaceChart
    var covered = false

    var body: some View {
        let restore: (() -> Void)? = covered ? nil : { store.expandedChart = nil }
        return VStack(spacing: 14) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(chart.title).font(EbbTheme.title)
                    if chart != .explorer {
                        Text(DiskFormat.locationName(store.status?.last?.root ?? ""))
                            .font(.system(size: 13)).foregroundStyle(EbbTheme.muted).lineLimit(1)
                            .help(store.status?.last?.root ?? "")
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
                if chart == .explorer {
                    // Reserve feedback in the title row; loading must not squeeze the folder trail.
                    let opening = store.cancellableBrowseOpening
                    ExplorerNavigationFeedback(path: store.pendingFolderPath, failure: store.exploreState.folderFailure,
                        retry: { path in Task { await store.openFolder(path) } },
                        staleMapPath: store.browseChartIsStale ? store.browsePath : nil, isLoading: store.loading,
                        stayHere: opening.map { request in { store.cancelBrowseOpening(request) } })
                        .frame(width: 220)
                }
                Button { store.expandedChart = nil } label: {
                    Label("Restore layout", systemImage: "arrow.down.right.and.arrow.up.left").font(.system(size: 13, weight: .medium))
                }.keyboardShortcut(.cancelAction).disabled(covered).help("Restore layout · Esc")
            }
            plot.frame(maxWidth: .infinity, maxHeight: .infinity)
        }.padding(18).frame(maxWidth: .infinity, maxHeight: .infinity).background(EbbTheme.paper)
            .onExitCommand(perform: restore)
            .accessibilityElement(children: .contain).accessibilityLabel("Expanded \(chart.title.lowercased())")
    }

    @ViewBuilder private var plot: some View {
        switch chart {
        case .explorer: ExpandedExplorerChart(store: store)
        case .overviewMap:
            if let snapshot = store.status?.last {
                DashboardMapView(store: store, snapshot: snapshot, revision: store.resultsRevision,
                                 slice: store.overviewSlice, phase: store.overviewPhase(.map), expanded: true)
            }
        case .capacity:
            if store.overviewPhase(.capacity) == .ready, let disk = store.volume, let snapshot = store.status?.last {
                DashboardStorageView(store: store, disk: disk, snapshot: snapshot, expanded: true)
            } else {
                Text(store.overviewPhase(.capacity) == .pending ? "Reading disk details…" : "Disk details couldn’t be read.")
                    .foregroundStyle(EbbTheme.muted).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        case .ages: AgeChartView(buckets: store.ages?.buckets ?? [], readPhase: store.overviewPhase(.ages), expanded: true)
        case .categories:
            WorkspaceScrollView { DashboardCategoriesView(store: store, expanded: true) }
        case .history: ExpandedHistoryChart(store: store)
        case .sources:
            if let graph = store.sources {
                ExpandedSourceChart(store:store,state:store.sourceFlowState,graph:graph)
            }
        }
    }
}
