import EbbCore
import SwiftUI

struct HistoryComparisonPanel: View {
    @ObservedObject var store: EbbStore
    @ObservedObject var state: HistoryState
    let snapshots: [Meta]
    private var rows: [Change] { state.diff.map { HistoryChangeListing.rows(in: $0, query: state.filter, filter: state.changeFilter) } ?? [] }
    private var contextKey: String { "\(state.root)|\(state.from)|\(state.to)|\(state.filter)|\(state.changeFilter.rawValue)" }
    private var status: String {
        if state.loading { return "Comparing…" }
        if state.error != nil { return "Comparison unavailable" }
        if state.diff == nil { return store.client == nil ? "Not connected" : "Preparing comparison…" }
        return "\(rows.count.formatted()) \(rows.count == 1 ? "folder change" : "folder changes")"
    }

    private var includeSeconds: Bool { DiskFormat.sharesMinute(snapshots.map(\.time)) }
    private func snapshotLabel(_ snapshot: Meta) -> String { includeSeconds ? DiskFormat.dateWithSeconds(snapshot.time) : DiskFormat.date(snapshot.time) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 18) {
                Text("Compare").font(.system(size: 15, weight: .semibold))
                Picker("From", selection: $state.from) {
                    ForEach(snapshots.filter { $0.id != state.to }) { Text(snapshotLabel($0)).tag($0.id) }
                }.frame(maxWidth: 290)
                Image(systemName: "arrow.right").foregroundStyle(EbbTheme.muted).accessibilityHidden(true)
                Picker("To", selection: $state.to) {
                    ForEach(snapshots.filter { $0.id != state.from }) { Text(snapshotLabel($0)).tag($0.id) }
                }.frame(maxWidth: 290)
                Spacer(minLength: 0)
            }.padding(.horizontal, 22).padding(.top, 16).padding(.bottom, 14)
            HStack(spacing: 16) {
                Picker("Changes", selection: $state.changeFilter) {
                    ForEach(HistoryChangeFilter.allCases, id: \.self) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented).labelsHidden().frame(width: 250)
                Spacer(minLength: 10)
                EbbSearchField(prompt: "Find a changed folder", text: $state.filter).frame(width: 250)
            }.padding(.horizontal, 22).padding(.bottom, 12)
            NativeHistoryChanges(rows: rows, state: state, contextKey: contextKey, root: state.root, open: { path in Task { await store.openFolder(path) } })
                .disabled(state.loading || state.error != nil || state.diff == nil)
                .overlay {
                    if state.loading { ProgressView("Comparing saved scans…").controlSize(.small) }
                    else if let error = state.error {
                        VStack(spacing: 10) {
                            Text("The scans could not be compared.").font(.system(size: 15, weight: .medium))
                            Text(error).font(.system(size: 13)).foregroundStyle(EbbTheme.muted).lineLimit(2).help(error)
                            Button("Try again") { state.comparisonAttempt += 1 }
                        }.padding(24).frame(maxWidth: 520)
                    } else if state.diff == nil {
                        if store.client == nil {
                            VStack(spacing: 10) {
                                Text("Connect to compare saved scans.").font(.system(size: 15, weight: .medium))
                                Button("Reconnect") { Task { await store.reconnect() } }.disabled(store.cleaning || store.busyAction != nil)
                            }
                        } else { ProgressView("Preparing comparison…").controlSize(.small) }
                    } else if rows.isEmpty {
                        Text(state.filter.isEmpty && state.changeFilter == .all ? "No folder changes of 10 MB or more." : "No changes match this filter.")
                            .font(.system(size: 14)).foregroundStyle(EbbTheme.muted)
                    }
                }
            Divider().opacity(0.5)
            HStack(spacing: 14) {
                Text(status)
                Spacer(minLength: 10)
                Text("Saved scans · 10 MB+ changes").help("The engine reports the folders that explain changes in allocated space. Parent and child changes may overlap; these rows are not a sum of disk space. Open a folder to browse the current scan, which may differ from these saved scans.")
            }.font(.system(size: 13)).foregroundStyle(EbbTheme.muted).padding(.horizontal, 22).frame(height: 36)
        }
    }
}
