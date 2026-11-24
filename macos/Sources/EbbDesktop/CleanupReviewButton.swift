import SwiftUI

struct CleanupReviewButton: View {
    @ObservedObject var store: EbbStore
    let selection: CleanupReviewSelection
    let title: String
    var body: some View {
        let scope = store.cleanupReviewScope
        let client = store.client
        Button(title) {
            guard let client, store.client === client, store.cleanupReviewScope == scope, store.canReviewCleanupFindings else { return }
            let request = selection.request
            Task {
                guard store.client === client, store.cleanupReviewScope == scope, store.canReviewCleanupFindings,
                      !Task.isCancelled else { return }
                await store.plan(request)
            }
        }.disabled(selection.isEmpty || !store.canReviewCleanupFindings || store.working)
            .help(store.canReviewCleanupFindings ? "Review exactly these cleanup items before anything changes." :
                "Load the current cleanup list before preparing a review.")
    }
}
