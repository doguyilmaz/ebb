import EbbCore
import SwiftUI

struct PathDetailView: View {
    @ObservedObject var store: EbbStore
    let target: PathDetailTarget
    let source: SidebarSection
    let openedByKeyboard: Bool
    let close: () -> Void
    private var path: String { target.path }
    @StateObject private var state = PathDetailState()
    @State private var revision = 0
    @FocusState private var backFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TogglePaneButton(title: "Back to \(source.rawValue)", symbol: "chevron.left", focused: backFocused, action: close)
                .focused($backFocused).keyboardShortcut(.cancelAction)
                .accessibilityIdentifier(source == .overview ? "storage.close-path-detail" : "browse.close-path-detail")
                .padding(.horizontal, 16)
            PathDetailPanel(store: store, state: state, path: path, layout: target.layout,
                dismiss: close, retry: { revision += 1 }, review: prepareReview, recordedOnly: target.recordedItem != nil)
        }
        .frame(maxWidth: 930, maxHeight: .infinity)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, StorageWorkspaceLayout.inset)
        .padding(.top, 14).padding(.bottom, StorageWorkspaceLayout.bottomInset)
        .background(EbbTheme.paper)
        .onAppear { if openedByKeyboard { backFocused = true } }
        .task(id: PathDetailRequestID(path: path, client: store.client, revision: revision, resultsRevision: store.resultsRevision)) {
            if let item = target.recordedItem { state.showRecorded(item) }
            else { await state.load(client: store.client, path: path) }
        }
        .onDisappear { state.cancel() }
    }

    private func prepareReview() {
        guard store.section == source, store.exploreState.detailTarget == target,
              state.ownsCurrentDetails(client: store.client, path: path), let item = state.phase.details?.item,
              !store.selectedPaths.contains(path) || item.cleanupProtection == nil,
              let review = WorkspaceSelectionReview(store: store, detailPath: path) else { return }
        Task { await review.open(in: store) }
    }
}
