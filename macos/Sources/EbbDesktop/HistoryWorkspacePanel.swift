import EbbCore
import SwiftUI

struct HistoryWorkspacePanel: View {
    @ObservedObject var store: EbbStore
    @ObservedObject var state: HistoryState
    @StateObject private var loadingGate = DelayedLoadingGate()
    private var snapshots: [Meta] { state.snapshots(in: store.history) }
    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 22) {
                EbbPageHeading(title: "History", subtitle: "Compare saved scans to see which folders grew or shrank.")
                Spacer(minLength: 10)
                if !store.history.isEmpty {
                    let roots = Array(Set(store.history.map(\.root))).sorted()
                    Picker("Folder", selection: $state.root) {
                        ForEach(roots, id: \.self) { Text(folderLabel(for: $0, in: roots)).tag($0) }
                    }.frame(maxWidth: 300).help(state.root)
                }
            }.padding(.horizontal, 22).padding(.top, 20).padding(.bottom, 14)
            if snapshots.isEmpty {
                if store.loading && !loadingGate.isVisible {
                    Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    EmptyState(title: store.loading ? "Reading scan history…" : "No saved scans yet", message: "Each completed scan adds a snapshot here.", symbol: "clock") { EmptyView() }
                }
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
        .onAppear { loadingGate.update(loading: snapshots.isEmpty && store.loading) }
        .onChange(of: store.loading) { loadingGate.update(loading: snapshots.isEmpty && $0) }
        .onChange(of: snapshots.isEmpty) { loadingGate.update(loading: $0 && store.loading) }
    }

    private func folderLabel(for root: String, in roots: [String]) -> String {
        let name = DiskFormat.locationName(root)
        let duplicates = roots.filter { DiskFormat.locationName($0) == name }
        guard duplicates.count > 1 else { return name }
        let parent = URL(fileURLWithPath: root).deletingLastPathComponent().lastPathComponent
        return parent.isEmpty || parent == "/" ? name : "\(name) (\(parent))"
    }
}
