import EbbCore
import SwiftUI

struct HistoryComparisonPanel: View {
    @ObservedObject var store: EbbStore
    @ObservedObject var state: HistoryState
    let snapshots: [Meta]
    private var key: HistoryComparisonKey { store.historyComparisonKey }
    private var contextKey: String { "\(key)|\(state.filter)|\(state.changeFilter.rawValue)" }
    private var currentSource: Bool {
        guard let source = state.source, let current = store.status?.last else { return false }
        return source.contains(current)
    }

    private func coverage(for key: HistoryComparisonKey, diff: DiffResponse?) -> ScanComparisonCoverage? {
        guard let source = key.source, key.from != key.to,
              let from = diff?.from ?? snapshots.first(where: { $0.id == key.from && source.contains($0) }),
              let to = diff?.to ?? snapshots.first(where: { $0.id == key.to && source.contains($0) }) else { return nil }
        return ScanComparisonCoverage(from: from, to: to)
    }

    var body: some View {
        let activeKey = key
        let diff = state.comparison(for: activeKey)
        let coverage = coverage(for: activeKey, diff: diff)
        let rows = diff.map { HistoryChangeListing.rows(in: $0, query: state.filter, filter: state.changeFilter) } ?? []
        let loading = state.comparisonKey == activeKey && state.loading
        let error = state.comparisonKey == activeKey ? state.error : nil
        let context = contextKey
        let selected = state.focusedChange.flatMap { focus in focus.context == context && rows.contains { $0.path == focus.path } ? focus.path : nil }
        let canBrowse = selected.map { canOpen($0, comparison: activeKey) } ?? false
        let open: (String) -> Void = { path in openCurrentFolder(path, comparison: activeKey, context: context) }
        VStack(spacing: 0) {
            HistoryScanPairPicker(from: $state.from, to: $state.to, snapshots: snapshots)
                .padding(.horizontal, 24).frame(height: 58)
            HStack(spacing: 16) {
                Picker("Changes", selection: $state.changeFilter) {
                    ForEach(HistoryChangeFilter.allCases, id: \.self) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented).labelsHidden().frame(width: 250)
                Spacer(minLength: 10)
                EbbSearchField(prompt: "Find a changed folder", text: $state.filter).frame(width: 250)
            }.padding(.horizontal, 24).padding(.bottom, 12)
            NativeHistoryChanges(rows: rows, state: state, contextKey: context, root: activeKey.source?.root ?? "",
                canOpen: { canOpen($0, comparison: activeKey) }, open: open)
                .disabled(loading || error != nil || diff == nil)
                .overlay {
                    if loading { ProgressView("Comparing saved scans…").controlSize(.small) }
                    else if let error {
                        VStack(spacing: 10) {
                            Text("The scans could not be compared.").font(.system(size: 15, weight: .medium))
                            Text(error).font(.system(size: 13)).foregroundStyle(EbbTheme.muted).lineLimit(2).help(error)
                            Button("Try again") { state.comparisonAttempt += 1 }
                        }.padding(24).frame(maxWidth: 520)
                    } else if diff == nil {
                        if store.client == nil {
                            VStack(spacing: 10) {
                                Text("Connect to compare saved scans.").font(.system(size: 15, weight: .medium))
                                Button("Reconnect") { Task { await store.reconnect() } }.disabled(store.cleaning || store.busyAction != nil)
                            }
                        } else { ProgressView("Preparing comparison…").controlSize(.small) }
                    } else if rows.isEmpty {
                        Text(emptyMessage(limited: coverage != nil))
                            .font(.system(size: 14)).foregroundStyle(EbbTheme.muted)
                    }
                }
            WorkspaceDivider()
            HStack(spacing: 14) {
                Text(status(count: rows.count, loading: loading, failed: error != nil, hasResult: diff != nil, limited: coverage != nil))
                Spacer(minLength: 10)
                if let coverage {
                    ScanComparisonCoverageNote(title: coverage.title(from: "From", to: "To"))
                } else {
                    Text(currentSource ? "Changes of 10 MB or more" : store.status?.last == nil ? "Scan this source to browse its folders" : "Current scan is from another source")
                        .lineLimit(1)
                        .help(currentSource ? "Folder changes may overlap. Browse opens the current scan for this source." : "Copy location is available from a changed folder’s menu.")
                }
                Button {
                    if let selected { open(selected) }
                } label: { Label("Open in Browse", systemImage: "arrow.right") }
                    .buttonStyle(.borderless).foregroundStyle(canBrowse ? EbbTheme.tide : EbbTheme.muted)
                    .disabled(!canBrowse)
            }.font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).padding(.horizontal, 24).frame(height: 36)
        }
    }

    private func emptyMessage(limited: Bool) -> String {
        guard state.filter.isEmpty && state.changeFilter == .all else { return "No changes match this filter." }
        return limited ? "No recorded differences of 10 MB or more." : "No folder changes of 10 MB or more."
    }

    private func status(count: Int, loading: Bool, failed: Bool, hasResult: Bool, limited: Bool) -> String {
        if loading { return "Comparing…" }
        if failed { return "Comparison unavailable" }
        if !hasResult { return store.client == nil ? "Not connected" : "Preparing comparison…" }
        let unit = limited ? (count == 1 ? "recorded difference" : "recorded differences")
            : (count == 1 ? "folder change" : "folder changes")
        return "\(count.formatted()) \(unit)"
    }

    private func canOpen(_ path: String, comparison: HistoryComparisonKey) -> Bool {
        comparison == key && state.comparison(for: comparison) != nil && currentSource &&
            comparison.source?.containsFolder(path) == true && store.client != nil
    }

    private func openCurrentFolder(_ path: String, comparison: HistoryComparisonKey, context: String) {
        guard context == contextKey, canOpen(path, comparison: comparison), let client = store.client, let scan = store.status?.last?.id else { return }
        Task {
            guard !Task.isCancelled, store.client === client, store.status?.last?.id == scan,
                  context == contextKey, canOpen(path, comparison: comparison) else { return }
            await store.openFolder(path)
        }
    }
}
