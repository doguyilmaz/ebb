import EbbCore

enum PathDetailPhase {
    case idle
    case loading
    case loaded(PathExplanation)
    case failed(String)
    case unavailable

    var details: PathExplanation? { if case .loaded(let value) = self { value } else { nil } }
}
