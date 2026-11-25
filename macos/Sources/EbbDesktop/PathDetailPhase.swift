import EbbCore

enum PathDetailPhase {
    case idle
    case loading
    case refreshing(PathExplanation)
    case refreshFailed(PathExplanation, String)
    case loaded(PathExplanation)
    case failed(String)
    case unavailable

    var details: PathExplanation? {
        switch self {
        case .loaded(let value), .refreshing(let value), .refreshFailed(let value, _): value
        default: nil
        }
    }

    var isCurrent: Bool { if case .loaded = self { true } else { false } }
    var refreshError: String? { if case .refreshFailed(_, let error) = self { error } else { nil } }
}
