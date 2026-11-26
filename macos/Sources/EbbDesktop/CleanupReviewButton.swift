import EbbCore
import SwiftUI

struct CleanupReviewButton: View {
    @ObservedObject var store: EbbStore
    let selection: CleanupReviewSelection
    let scope: CleanupReviewScope
    let title: String
    var checkedIDs: Set<String>? = nil
    @State private var locationIssue: SavedLocationIssue? = nil
    var body: some View {
        let client = store.client
        Button(title) {
            guard let client, canPrepare(on: client) else { return }
            let request = selection.request(scanID: scope.scanID)
            Task {
                guard !Task.isCancelled, canPrepare(on: client) else { return }
                await store.plan(request)
            }
        }.disabled(selection.isEmpty || !store.canReviewCleanupFindings || store.working || sourceUnavailable)
            .help(sourceUnavailable ? "Choose a location and scan again before preparing a review." :
                  store.canReviewCleanupFindings ? "Review exactly these cleanup items before anything changes." :
                  "Load the current cleanup list before preparing a review.")
            .onReceive(store.liveScan.$savedLocationIssue) { locationIssue = $0 }
    }

    private var sourceUnavailable: Bool {
        guard let locationIssue else { return false }
        return locationIssue.root == store.status?.last?.root
    }

    private func canPrepare(on client: EbbClient) -> Bool {
        store.client === client && store.cleanupReviewScope == scope && store.canReviewCleanupFindings &&
            (checkedIDs == nil || checkedIDs == store.selectedFindings)
    }
}
