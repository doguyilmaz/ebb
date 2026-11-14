enum ReviewQueuePhase: Equatable {
    case unloaded
    case loading(snapshot: Bool)
    case ready
    case failed(message: String, snapshot: Bool)

    var isLoading: Bool { if case .loading = self { return true }; return false }
    var error: String? { if case .failed(let message, _) = self { return message }; return nil }
    var hasSnapshot: Bool {
        switch self {
        case .unloaded: return false
        case .ready: return true
        case .loading(let snapshot), .failed(_, let snapshot): return snapshot
        }
    }
}
