import Combine
import EbbCore

@MainActor
final class HistoryState: ObservableObject {
    @Published var from = ""
    @Published var to = ""
    @Published var diff: DiffResponse?
    @Published var loading = false
    @Published var error: String?
    func pick(_ snapshot: Meta, in snapshots: [Meta]) {
        guard snapshot.id != from && snapshot.id != to else { return }
        let end = snapshots.first(where: { $0.id == to })?.time ?? ""
        if snapshot.time > end { to = snapshot.id } else { from = snapshot.id }
    }
}
