import EbbCore
import Foundation

/// Carry the selection the user saw, from the same scan and connection.
@MainActor
struct BrowseDetailReview {
    private let client: EbbClient
    private let scanID: String
    private let presentationID: UUID
    private let paths: Set<String>
    private let findings: Set<String>
    private let selection: PlanRequest

    init?(store: EbbStore, path: String) {
        guard let client = store.client, let scanID = store.status?.last?.id,
              let target = store.exploreState.detailTarget, target.path.utf8.elementsEqual(path.utf8), target.recordedItem == nil,
              !store.selectedPaths.isEmpty || !store.selectedFindings.isEmpty,
              !store.working, store.currentSavedLocationIssue == nil,
              store.selectedFindings.isEmpty || store.canReviewCleanupFindings else { return nil }
        self.client = client
        self.scanID = scanID
        presentationID = store.exploreState.detailPresentationID
        paths = store.selectedPaths
        findings = store.selectedFindings
        selection = store.cleanupSelection
    }

    func owns(in store: EbbStore) -> Bool {
        store.client === client && store.status?.last?.id == scanID &&
            store.exploreState.detailPresentationID == presentationID && store.selectedPaths == paths &&
            store.selectedFindings == findings && (findings.isEmpty ||
                store.canAnnotateCleanupFindings && store.findingsState.read.scanID == selection.findingScanId)
    }

    func open(in store: EbbStore) async {
        guard store.reviewPlan == nil else { return }
        await store.plan(selection, browseDetailReview: self)
    }
}
