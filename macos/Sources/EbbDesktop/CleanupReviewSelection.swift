import EbbCore

struct CleanupReviewSelection {
    let findingIDs: [String]
    init(_ findings: [FindingView]) { findingIDs = Set(findings.filter(\.canReview).map(\.id)).sorted() }
    func request(scanID: String? = nil) -> PlanRequest {
        PlanRequest(findingIds: findingIDs, findingScanId: scanID, source: "ui")
    }
    var isEmpty: Bool { findingIDs.isEmpty }
}
