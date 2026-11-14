import EbbCore
import SwiftUI

struct PathDetailView: View {
    @ObservedObject var store: EbbStore
    let path: String
    @Environment(\.dismiss) private var dismiss
    @StateObject private var state = PathDetailState()
    @State private var revision = 0

    var body: some View {
        PathDetailPanel(store: store, state: state, path: path, dismiss: { dismiss() }, retry: { revision += 1 })
            .task(id: PathDetailRequestID(path: path, client: store.client, revision: revision)) { await state.load(client: store.client, path: path) }
            .onDisappear { state.cancel() }
    }
}
