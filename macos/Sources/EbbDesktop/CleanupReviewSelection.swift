import EbbCore

struct CleanupReviewSelection {
    let findingIDs: [String]
    init(_ findings: [FindingView]) { findingIDs = Set(findings.filter(\.canReview).map(\.id)).sorted() }
    var request: PlanRequest { PlanRequest(findingIds: findingIDs, source: "ui") }
    var isEmpty: Bool { findingIDs.isEmpty }
}
