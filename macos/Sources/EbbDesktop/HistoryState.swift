import Combine
import EbbCore
import Foundation

@MainActor
final class HistoryState: ObservableObject {
    @Published var from = ""
    @Published var to = ""
    @Published var source: HistoryScanSource?
    @Published var diff: DiffResponse? { didSet { filtered = nil } }
    private var filtered: (query: String, kind: HistoryChangeFilter, rows: [Change])?
    @Published var loading = false
    @Published var error: String?
    @Published var filter = ""
    @Published var changeFilter: HistoryChangeFilter = .all
    @Published var comparisonAttempt = 0
    var comparisonRequest = UUID()
    var comparisonKey: HistoryComparisonKey?
    var changeContext = ""
    var changePosition: CGFloat = 0
    @Published var focusedChange: HistoryChangeFocus?

    func rows(for key: HistoryComparisonKey) -> [Change] {
        guard let diff = comparison(for: key) else { return [] }
        if let filtered, filtered.query == filter, filtered.kind == changeFilter { return filtered.rows }
        let rows = HistoryChangeListing.rows(in: diff, query: filter, filter: changeFilter)
        filtered = (filter, changeFilter, rows)
        return rows
    }

    func snapshots(in all: [Meta]) -> [Meta] {
        guard let source else { return [] }
        return all.filter(source.contains)
    }

    func reconcile(in all: [Meta], preferred: Meta?) {
        if source == nil || snapshots(in: all).isEmpty {
            let exact = preferred.map(HistoryScanSource.init)
            if let exact, all.contains(where: exact.contains) { source = exact }
            else { source = (all.first { $0.root == preferred?.root } ?? all.first).map(HistoryScanSource.init) }
        }
        let matching = snapshots(in: all)
        if !matching.contains(where: { $0.id == to }) { to = matching.first?.id ?? "" }
        if !matching.contains(where: { $0.id == from && $0.id != to }) { restoreFrom(in: matching) }
    }

    /// Keeps the pair chronological when From has to be chosen again (for example a
    /// second scan arriving after the first). `matching` is newest first.
    private func restoreFrom(in matching: [Meta]) {
        guard let index = matching.firstIndex(where: { $0.id == to }) else { from = ""; return }
        if let older = matching[(index + 1)...].first { from = older.id }
        else if index > 0 { from = to; to = matching[0].id }
        else { from = "" }
    }
    func pick(_ snapshot: Meta, in snapshots: [Meta]) {
        guard source?.contains(snapshot) == true, snapshot.id != from && snapshot.id != to else { return }
        let end = snapshots.first(where: { $0.id == to }).map { DiskFormat.timestamp($0.time) } ?? 0
        if DiskFormat.timestamp(snapshot.time) > end { to = snapshot.id } else { from = snapshot.id }
    }
}

struct HistoryChangeFocus: Equatable {
    let context: String
    let path: String
}
