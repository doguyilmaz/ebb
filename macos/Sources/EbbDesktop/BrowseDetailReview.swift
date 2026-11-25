import EbbCore

/// Wait for the detail sheet to close before presenting the workspace review.
/// Only carry the selection the user saw, from the same scan and connection.
@MainActor
struct BrowseDetailReview {
    private let client: EbbClient
    private let scanID: String
    private let selection: PlanRequest

    init?(store: EbbStore, path: String) {
        guard let client = store.client, let scanID = store.status?.last?.id,
              store.selectedPaths.contains(path), !store.working, store.currentSavedLocationIssue == nil else { return nil }
        self.client = client
        self.scanID = scanID
        selection = store.cleanupSelection
    }

    func open(in store: EbbStore) async {
        guard store.client === client, store.status?.last?.id == scanID,
              store.cleanupSelection == selection, store.reviewPlan == nil else { return }
        await store.plan(selection)
    }
}
