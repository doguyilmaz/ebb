import EbbCore

enum PathAgePhase {
    case idle
    case loading
    case loaded(AgeDistribution)
    case failed(String)
}
