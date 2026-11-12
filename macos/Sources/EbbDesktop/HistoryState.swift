import Combine
import EbbCore

@MainActor
final class HistoryState: ObservableObject {
    @Published var from = ""
    @Published var to = ""
    @Published var diff: DiffResponse?
    @Published var loading = false
    @Published var error: String?
}
