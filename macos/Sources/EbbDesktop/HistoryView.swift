import EbbCore
import SwiftUI

struct HistoryView: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var state: HistoryState

    init(store: EbbStore) { self.store = store; state = store.historyState }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                EbbPageHeading(title: "History", subtitle: "Pick two scans to see what grew and what shrank between them.")
                if store.history.isEmpty && !store.loading {
                    Text("Each completed scan adds a snapshot here.").foregroundStyle(EbbTheme.muted)
                } else {
                    EbbCard {
                        HStack {
                            Text("Visible in each scan").font(EbbTheme.strong(15))
                            Spacer()
                            Text("\(store.history.count) scans").foregroundStyle(EbbTheme.muted)
                        }
                        HistoryTimeline(snapshots: store.history, from: state.from, to: state.to, pick: pick)
                    }
                    if store.history.count < 2 {
                        Text("After a second scan, compare how space changed.").foregroundStyle(EbbTheme.muted)
                    } else {
                        EbbCard {
                            HStack {
                                Text("What changed").font(EbbTheme.strong(15))
                                Spacer()
                                Picker("From", selection: $state.from) {
                                    ForEach(store.history.filter { $0.id != state.to }) { Text(DiskFormat.date($0.time)).tag($0.id) }
                                }.frame(maxWidth: 260)
                                Picker("To", selection: $state.to) {
                                    ForEach(store.history.filter { $0.id != state.from }) { Text(DiskFormat.date($0.time)).tag($0.id) }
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
            .task(id: "\(state.from)|\(state.to)") { await compare() }
    }

    private func reconcile() {
        guard let newest = store.history.first else { return }
        if !store.history.contains(where: { $0.id == state.to }) { state.to = newest.id }
        if !store.history.contains(where: { $0.id == state.from }) {
            state.from = store.history.first(where: { $0.id != state.to && $0.root == newest.root })?.id ?? store.history.dropFirst().first?.id ?? ""
        }
    }

    private func pick(_ snapshot: Meta) {
        if snapshot.id == state.from || snapshot.id == state.to { return }
        let end = store.history.first(where: { $0.id == state.to })?.time ?? ""
        if snapshot.time > end { state.to = snapshot.id } else { state.from = snapshot.id }
    }

    private func compare() async {
        guard !state.from.isEmpty, !state.to.isEmpty, let client = store.client else { return }
        state.loading = true; state.error = nil; state.diff = nil
        defer { if !Task.isCancelled { state.loading = false } }
        do {
            let value: DiffResponse = try await client.get(DiskFormat.query("/history/diff", ["from": state.from, "to": state.to]))
            if !Task.isCancelled { state.diff = value }
        } catch { if !Task.isCancelled { state.error = error.localizedDescription } }
    }
}
