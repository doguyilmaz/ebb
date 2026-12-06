import EbbCore

enum ServiceReviewPhase: Equatable {
    case checking
    case result(ServiceReview)
    case failed(String)
}
