import EbbCore
import SwiftUI

struct HistoryView: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var state: HistoryState

    init(store: EbbStore) { self.store = store; state = store.historyState }
    private var snapshots: [Meta] { state.snapshots(in: store.history) }
    private var key: HistoryComparisonKey {
        .init(client: store.client.map(ObjectIdentifier.init), root: state.root, from: state.from, to: state.to, revision: store.resultsRevision, attempt: state.comparisonAttempt)
    }

    var body: some View {
        HistoryWorkspacePanel(store: store, state: state)
        .onAppear { reconcile() }.onChange(of: store.history) { _ in reconcile() }
        .onChange(of: state.root) { _ in reconcile() }
        .task(id: key) { await compare() }
        .onDisappear { state.clearComparison() }
    }
    private func reconcile() { state.reconcile(in: store.history, preferredRoot: store.status?.last?.root) }
    private func compare() async {
        let matching = snapshots
        guard !state.from.isEmpty, state.from != state.to,
              matching.contains(where: { $0.id == state.from }), matching.contains(where: { $0.id == state.to }),
              let client = store.client else { state.clearComparison(); return }
        let query = DiskFormat.query("/history/diff", ["from": state.from, "to": state.to])
        await state.loadComparison { try await client.get(query) }
    }
}
