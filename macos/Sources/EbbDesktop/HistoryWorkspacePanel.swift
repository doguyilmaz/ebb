import EbbCore
import SwiftUI

struct HistoryWorkspacePanel: View {
    @ObservedObject var store: EbbStore
    @ObservedObject var state: HistoryState
    private var snapshots: [Meta] { state.snapshots(in: store.history) }
    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 22) {
                EbbPageHeading(title: "History", subtitle: "Compare saved scans to see which folders grew or shrank.")
                Spacer(minLength: 10)
                if !store.history.isEmpty {
                    Picker("Folder", selection: $state.root) {
                        ForEach(Array(Set(store.history.map(\.root))).sorted(), id: \.self) { Text(($0 as NSString).abbreviatingWithTildeInPath).tag($0) }
                    }.frame(maxWidth: 300).help(state.root)
                }
            }.padding(.horizontal, 22).padding(.top, 20).padding(.bottom, 14)
            if snapshots.isEmpty {
                EmptyState(title: store.loading ? "Reading scan history…" : "No saved scans yet", message: "Each completed scan adds a snapshot here.", symbol: "clock") { EmptyView() }
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Visible in each scan").font(.system(size: 14, weight: .semibold))
                        Spacer()
                        if snapshots.count == 1, let snapshot = snapshots.first {
                            Text(DiskFormat.date(snapshot.time)).font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                        }
                        Text("\(snapshots.count.formatted()) \(snapshots.count == 1 ? "scan" : "scans")").font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                        ChartExpandButton(chart: .history) { store.expandedChart = .history }
                    }
                    HistoryTimeline(snapshots: snapshots, from: state.from, to: state.to, pick: { state.pick($0, in: snapshots) }, height: 160)
                }.padding(.horizontal, 22).padding(.bottom, 14)
                Divider().opacity(0.5)
                if snapshots.count < 2 {
                    EmptyState(title: "One scan saved", message: "Scan this folder again to compare what changed.", symbol: "chart.xyaxis.line") { EmptyView() }
                } else {
                    HistoryComparisonPanel(store: store, state: state, snapshots: snapshots)
                }
            }
        }
    }
}
