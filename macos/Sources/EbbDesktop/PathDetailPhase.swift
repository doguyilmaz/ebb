import EbbCore

enum PathDetailPhase {
    case idle
    case loading
    case refreshing(PathExplanation)
    case loaded(PathExplanation)
    case failed(String)
    case unavailable

    var details: PathExplanation? {
        switch self {
        case .loaded(let value), .refreshing(let value): value
        default: nil
        }
    }

    var isCurrent: Bool { if case .loaded = self { true } else { false } }
}
