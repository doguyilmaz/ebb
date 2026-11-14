import Combine
import EbbCore
import Foundation

@MainActor
final class HistoryState: ObservableObject {
    @Published var from = ""
    @Published var to = ""
    @Published var root = ""
    @Published var diff: DiffResponse?
    @Published var loading = false
    @Published var error: String?
    @Published var filter = ""
    @Published var changeFilter: HistoryChangeFilter = .all
    @Published var comparisonAttempt = 0
    var comparisonRequest = UUID()
    var changeContext = ""
    var changePosition: CGFloat = 0

    func snapshots(in all: [Meta]) -> [Meta] { all.filter { $0.root == root } }

    func reconcile(in all: [Meta], preferredRoot: String?) {
        if !all.contains(where: { $0.root == root }) {
            root = preferredRoot.flatMap { preferred in all.contains(where: { $0.root == preferred }) ? preferred : nil } ?? all.first?.root ?? ""
        }
        let matching = snapshots(in: all)
        if !matching.contains(where: { $0.id == to }) { to = matching.first?.id ?? "" }
        if !matching.contains(where: { $0.id == from && $0.id != to }) { from = matching.first(where: { $0.id != to })?.id ?? "" }
    }
    func pick(_ snapshot: Meta, in snapshots: [Meta]) {
        guard snapshot.id != from && snapshot.id != to else { return }
        let end = snapshots.first(where: { $0.id == to })?.time ?? ""
        if snapshot.time > end { to = snapshot.id } else { from = snapshot.id }
    }
}
