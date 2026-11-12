import EbbCore
import SwiftUI

struct HistoryView: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var state: HistoryState

    init(store: EbbStore) { self.store = store; state = store.historyState }
    private var snapshots: [Meta] { state.snapshots(in: store.history) }

    var body: some View {
        WorkspaceScrollView {
            VStack(alignment: .leading, spacing: 18) {
                EbbPageHeading(title: "History", subtitle: "Pick two scans to see what grew and what shrank between them.")
                if !store.history.isEmpty {
                    Picker("Scanned folder", selection: $state.root) {
                        ForEach(Array(Set(store.history.map(\.root))).sorted(), id: \.self) { Text($0).tag($0) }
                    }.frame(maxWidth: 600).controlSize(.large)
                }
                if store.history.isEmpty && !store.loading {
                    Text("Each completed scan adds a snapshot here.").foregroundStyle(EbbTheme.muted)
                } else {
                    EbbCard {
                        HStack {
                            Text("Visible in each scan").font(EbbTheme.strong(15))
                            Spacer()
                            Text("\(snapshots.count) \(snapshots.count == 1 ? "scan" : "scans")").foregroundStyle(EbbTheme.muted)
                            ChartExpandButton(chart: .history) { store.expandedChart = .history }.disabled(store.history.isEmpty)
                        }
                        HistoryTimeline(snapshots: snapshots, from: state.from, to: state.to, pick: pick)
                    }
                    if snapshots.count < 2 {
                        Text("After a second scan, compare how space changed.").foregroundStyle(EbbTheme.muted)
                    } else {
                        EbbCard {
                            HStack {
                                Text("What changed").font(EbbTheme.strong(15))
                                Spacer()
                                Picker("From", selection: $state.from) {
                                    ForEach(snapshots.filter { $0.id != state.to }) { Text(DiskFormat.date($0.time)).tag($0.id) }
                                }.frame(maxWidth: 260)
                                Picker("To", selection: $state.to) {
                                    ForEach(snapshots.filter { $0.id != state.from }) { Text(DiskFormat.date($0.time)).tag($0.id) }
                                }.frame(maxWidth: 260)
                            }
                            if state.loading { ProgressView("Comparing…").padding(20) }
                            if let error = state.error { Text(error).foregroundStyle(EbbTheme.orange) }
                            if let diff = state.diff { HistoryChanges(diff: diff, open: { path in Task { await store.openFolder(path) } }) }
                        }
                    }
                }
            }.padding(22)
        }.font(EbbTheme.body(12)).onAppear { reconcile() }.onChange(of: store.history) { _ in reconcile() }
            .onChange(of: state.root) { _ in reconcile() }
            .task(id: "\(state.from)|\(state.to)") { await compare() }
    }

    private func reconcile() {
        state.reconcile(in: store.history, preferredRoot: store.status?.last?.root)
    }

    private func pick(_ snapshot: Meta) { state.pick(snapshot, in: snapshots) }

    private func compare() async {
        guard !state.from.isEmpty, !state.to.isEmpty, let client = store.client else { state.diff = nil; state.loading = false; return }
        state.loading = true; state.error = nil; state.diff = nil
        defer { if !Task.isCancelled { state.loading = false } }
        do {
            let value: DiffResponse = try await client.get(DiskFormat.query("/history/diff", ["from": state.from, "to": state.to]))
            if !Task.isCancelled { state.diff = value }
        } catch { if !Task.isCancelled { state.error = error.localizedDescription } }
    }
}
