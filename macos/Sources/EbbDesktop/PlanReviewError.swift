import Foundation

enum PlanReviewError: LocalizedError {
    case busy, unsupported, unavailable
    case duplicatePreviewChanged
    case location(SavedLocationIssue)
    var errorDescription: String? {
        switch self {
        case .busy: "Another cleanup is running. Wait for its result before continuing."
        case .unsupported: "This engine cannot discard reviews. Reconnect with the updated ebb engine or let this review expire."
        case .unavailable: "This review is no longer available. Prepare a new review from your selection."
        case .duplicatePreviewChanged: "A copy changed. Search again in Duplicates before reviewing it."
        case .location(let issue) where issue.failure == .accessDenied: issue.title + ". " + issue.cleanupRecoveryAdvice
        case .location(let issue): issue.title + ". " + (issue.recoveryAdvice ?? "Choose a location and prepare a new review.")
        }
    }
}

enum DuplicateReviewIssue: String {
    case savedCopiesChanged = "duplicates-changed"
    case expired = "folder-search-expired"
    case changed = "folder-duplicates-changed"

    var message: String {
        switch self {
        case .savedCopiesChanged: "A reviewed copy changed. Search again in Duplicates before moving any files."
        case .expired: "This search expired. No files moved. Search this folder again."
        case .changed: "The reviewed copies changed. No files moved. Search this folder again."
        }
    }
}
