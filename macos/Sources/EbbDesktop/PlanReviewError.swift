import Foundation

enum PlanReviewError: LocalizedError {
    case busy, unsupported, unavailable
    var errorDescription: String? {
        switch self {
        case .busy: "Another cleanup is running. Wait for its result before continuing."
        case .unsupported: "This engine cannot discard reviews. Reconnect with the updated ebb engine or let this review expire."
        case .unavailable: "This review is no longer available. Prepare a new review from your selection."
        }
    }
}
