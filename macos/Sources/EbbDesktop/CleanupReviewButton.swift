import EbbCore
import SwiftUI

struct CleanupReviewButton: View {
    @ObservedObject var store: EbbStore
    let selection: CleanupReviewSelection
    let scope: CleanupReviewScope
    let title: String
    var checkedIDs: Set<String>? = nil
    var inspectionKey: String? = nil
    @State private var locationIssue: SavedLocationIssue? = nil
    @State private var checkingSavedLocation = false
    var body: some View {
        let client = store.client
        Button(title) {
            guard let client else { return }
            Task {
                await store.prepareCleanupReview(selection, scope: scope, checkedIDs: checkedIDs,
                    inspectionKey: inspectionKey, on: client)
            }
        }.disabled(selection.isEmpty || !store.canReviewCleanupFindings || store.working || store.loading || sourceUnavailable || checkingSavedLocation)
            .help(checkingSavedLocation ? "Wait for ebb to verify the scan location." :
                  sourceIssue?.cleanupRecoveryAdvice ?? (
                  store.loading ? "Ebb is reading the current cleanup list." :
                  store.working ? "Wait for the current operation to finish before preparing a review." :
                  store.canReviewCleanupFindings ? "See exactly what will be removed. Nothing changes until you confirm." :
                  "Load the current cleanup list before preparing a review."))
            .onReceive(store.liveScan.$savedLocationIssue) { locationIssue = $0 }
            .onReceive(store.liveScan.$checkingSavedLocation.removeDuplicates()) { checkingSavedLocation = $0 }
    }

    private var sourceUnavailable: Bool { sourceIssue != nil }

    private var sourceIssue: SavedLocationIssue? {
        guard let locationIssue, locationIssue.root == store.status?.last?.root else { return nil }
        return locationIssue
    }
}
