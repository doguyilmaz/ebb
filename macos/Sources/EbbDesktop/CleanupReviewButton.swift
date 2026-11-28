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
    var body: some View {
        let client = store.client
        Button(title) {
            guard let client else { return }
            Task {
                await store.prepareCleanupReview(selection, scope: scope, checkedIDs: checkedIDs,
                    inspectionKey: inspectionKey, on: client)
            }
        }.disabled(selection.isEmpty || !store.canReviewCleanupFindings || store.working || store.loading || sourceUnavailable)
            .help(sourceUnavailable ? "Choose a location and scan again before preparing a review." :
                  store.loading ? "Ebb is reading the current cleanup list." :
                  store.working ? "Wait for the current operation to finish before preparing a review." :
                  store.canReviewCleanupFindings ? "Review exactly these cleanup items before anything changes." :
                  "Load the current cleanup list before preparing a review.")
            .onReceive(store.liveScan.$savedLocationIssue) { locationIssue = $0 }
    }

    private var sourceUnavailable: Bool {
        guard let locationIssue else { return false }
        return locationIssue.root == store.status?.last?.root
    }
}
