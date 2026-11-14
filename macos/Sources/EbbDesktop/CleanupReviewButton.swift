import SwiftUI

struct CleanupReviewButton: View {
    @ObservedObject var store: EbbStore
    let selection: CleanupReviewSelection
    let title: String
    var body: some View {
        Button(title) {
            guard let client = store.client else { return }
            let request = selection.request
            Task {
                guard store.client === client, !Task.isCancelled else { return }
                await store.plan(request)
            }
        }.disabled(selection.isEmpty || store.client == nil || store.working)
            .help(store.client == nil ? "Connect to ebb before preparing a removal review." : "Review exactly these cleanup items before anything changes.")
    }
}
