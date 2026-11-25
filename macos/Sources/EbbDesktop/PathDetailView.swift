import EbbCore
import SwiftUI

struct PathDetailView: View {
    @ObservedObject var store: EbbStore
    let target: PathDetailTarget
    let prepareReview: () -> Void
    private var path: String { target.path }
    @Environment(\.dismiss) private var dismiss
    @StateObject private var state = PathDetailState()
    @State private var revision = 0

    var body: some View {
        PathDetailPanel(store: store, state: state, path: path, layout: target.layout,
            dismiss: { dismiss() }, retry: { revision += 1 }, review: prepareReview)
            .task(id: PathDetailRequestID(path: path, client: store.client, revision: revision, resultsRevision: store.resultsRevision)) {
                await state.load(client: store.client, path: path)
            }
            .onDisappear { state.cancel() }
    }
}
