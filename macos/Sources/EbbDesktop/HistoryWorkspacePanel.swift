import EbbCore
import SwiftUI

struct HistoryWorkspacePanel: View {
    @ObservedObject var store: EbbStore
    @ObservedObject var state: HistoryState
    @StateObject private var loadingGate = DelayedLoadingGate()
    private var snapshots: [Meta] { state.snapshots(in: store.history) }
    private var sources: [HistoryScanSource: [Meta]] { Dictionary(grouping: store.history, by: HistoryScanSource.init) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 22) {
                EbbPageHeading(title: "History", subtitle: "Compare saved scans to see which folders grew or shrank.")
                Spacer(minLength: 10)
                if !store.history.isEmpty {
                    let grouped = sources
                    let options = grouped.keys.sorted {
                        if $0.root != $1.root { return $0.root < $1.root }
                        return (grouped[$0]?.first?.id ?? "") > (grouped[$1]?.first?.id ?? "")
                    }
                    Picker("Scan source", selection: $state.source) {
                        if state.source == nil { Text("Choose a source").tag(Optional<HistoryScanSource>.none) }
                        ForEach(options, id: \.self) { source in
                            Text(folderLabel(for: source, in: grouped)).tag(Optional(source))
                        }
                    }.frame(maxWidth: 390, alignment: .trailing).help(state.source?.root ?? "")
                }
            }.padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 14)
            if snapshots.isEmpty {
                if store.loading && !loadingGate.isVisible {
                    Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    EmptyState(title: store.loading ? "Reading scan history…" : "No saved scans yet", message: "Each completed scan adds a snapshot here.", symbol: "clock") {
                        if !store.loading { scanButton("Scan now") }
                    }
                }
            } else {
                VStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Scanned space").font(EbbTheme.heading).accessibilityAddTraits(.isHeader)
                                if let source = state.source {
                                    Text(source.root).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                                        .lineLimit(1).truncationMode(.middle).help(source.root)
                                }
                            }
                            Spacer()
                            if snapshots.count == 1, let snapshot = snapshots.first {
                                Text(DiskFormat.date(snapshot.time)).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                            }
                            Text("\(snapshots.count.formatted()) \(snapshots.count == 1 ? "scan" : "scans")").font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                            ChartExpandButton(chart: .history) { store.expandedChart = .history }
                        }
                        HistoryTimeline(snapshots: snapshots, from: state.from, to: state.to, pick: { state.pick($0, in: snapshots) }, height: 142)
                    }.padding(.horizontal, 24).padding(.top, 14).padding(.bottom, 10)
                    WorkspaceDivider()
                    if snapshots.count < 2 {
                        EmptyState(title: "One scan saved", message: "Scan this source again to compare what changed.", symbol: "chart.xyaxis.line") {
                            if let last = store.status?.last, state.source?.contains(last) == true { scanButton("Scan again") }
                        }
                    } else {
                        HistoryComparisonPanel(store: store, state: state, snapshots: snapshots)
                    }
                }.modifier(StorageWorkspacePanel())
                    .padding(.horizontal, StorageWorkspaceLayout.inset)
                    .padding(.bottom, StorageWorkspaceLayout.bottomInset)
            }
        }
        .onAppear { loadingGate.update(loading: snapshots.isEmpty && store.loading) }
        .onChange(of: store.loading) { loadingGate.update(loading: snapshots.isEmpty && $0) }
        .onChange(of: snapshots.isEmpty) { loadingGate.update(loading: $0 && store.loading) }
    }

    private func scanButton(_ title: String) -> some View {
        Button(title) { Task { await store.scanCurrentLocation() } }
            .disabled(store.working || store.scanRunning)
    }

    private func folderLabel(for source: HistoryScanSource, in grouped: [HistoryScanSource: [Meta]]) -> String {
        let name = DiskFormat.locationName(source.root)
        let label = grouped.keys.contains { $0.root != source.root && DiskFormat.locationName($0.root) == name } ? source.root : name
        guard grouped.keys.contains(where: { $0 != source && $0.root == source.root }) else { return label }
        if source.identity == nil { return label + " · identity not recorded" }
        guard let latest = grouped[source]?.first else { return label }
        return label + " · " + DiskFormat.dateWithSeconds(latest.time)
    }
}
