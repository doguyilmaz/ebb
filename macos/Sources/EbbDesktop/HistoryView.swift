import EbbCore
import SwiftUI

struct HistoryView: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var state: HistoryState

    init(store: EbbStore) { self.store = store; state = store.historyState }
    private var snapshots: [Meta] { state.snapshots(in: store.history) }

    var body: some View {
        HistoryWorkspacePanel(store: store, state: state)
        .onAppear { reconcile() }.onChange(of: store.history) { _ in reconcile() }
        .onChange(of: state.source) { _ in reconcile() }
        .task(id: store.historyComparisonKey) { await compare() }
        .onDisappear { state.clearComparison() }
    }
    private func reconcile() { state.reconcile(in: store.history, preferred: store.status?.last) }
    private func compare() async {
        guard !Task.isCancelled else { return }
        let key = store.historyComparisonKey
        let matching = snapshots
        guard !key.from.isEmpty, key.from != key.to,
              matching.contains(where: { $0.id == key.from }), matching.contains(where: { $0.id == key.to }),
              let client = store.client else { state.clearComparison(); return }
        let query = DiskFormat.query("/history/diff", ["from": key.from, "to": key.to])
        await state.loadComparison(for: key) { try await client.get(query) }
    }
}
