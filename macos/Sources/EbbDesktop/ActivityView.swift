import EbbCore
import SwiftUI

struct ActivityView: View {
    @ObservedObject var store: EbbStore
    @ObservedObject var state: OperationHistoryState
    private struct RestoreRequest: Identifiable {
        let scope: OperationPlanRestore
        let owner: EbbClient
        let id = UUID()
    }

    @State private var restore: RestoreRequest?
    @StateObject private var loadingGate = DelayedLoadingGate()
    init(store: EbbStore) { self.store = store; self.state = store.operationHistory }
    private var isWaiting: Bool { state.phase.loading || store.loading }
    var body: some View {
        let rows = store.client == nil ? [] : state.listing
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                EbbPageHeading(title: "Removed files", subtitle: state.resultPlanID == nil
                    ? "See what changed and put files back from the Trash."
                    : "See which files moved, were deleted, or still need attention.")
                if let planID = state.resultPlanID {
                    Label("This cleanup", systemImage: "clock.arrow.circlepath")
                        .font(EbbTheme.body.weight(.medium)).foregroundStyle(EbbTheme.tide)
                    if store.engineCapabilities.contains("reviewed-restore-v1"), let client = store.client,
                       let scope = state.planRestore(for: planID) {
                        let hasRun = state.planRestoreRun?.planID == planID
                        if hasRun || !scope.eligible.isEmpty {
                            Button(hasRun ? "Restore results…" : "Put back from Trash…") {
                                reviewRestore(scope, client)
                            }.accessibilityIdentifier("history.cleanup.restore")
                        }
                    }
                    Button("All history") { state.showAllHistory() }
                }
                Button { refresh() } label: { Image(systemName: "arrow.clockwise") }.help("Refresh cleanup history").accessibilityLabel("Refresh cleanup history")
                    .disabled(state.phase.loading || store.client == nil)
            }.padding(.horizontal, 24).frame(height: 78)
            VStack(spacing: 0) {
                filters
                WorkspaceDivider()
                GeometryReader { geometry in
                    let width = StorageWorkspaceLayout.inspectorWidth(in: geometry.size.width)
                    HStack(spacing: 0) {
                        NativeOperationHistory(rows: rows, state: state, contextKey: state.contextKey, reveal: { store.reveal($0) })
                            .disabled(store.client == nil)
                            .overlay { listMessage(rows: rows) }
                        WorkspaceDivider(axis: .vertical)
                        OperationReceiptInspector(store: store, receipt: state.selectedID.flatMap { id in rows.first { $0.id == id } }, reviewRestore: reviewRestore)
                            .frame(width: width)
                    }
                }
                WorkspaceDivider()
                footer(shown: rows.count)
            }.modifier(StorageWorkspacePanel())
                .padding(.horizontal, StorageWorkspaceLayout.inset)
                .padding(.bottom, StorageWorkspaceLayout.bottomInset)
        }
        .sheet(item: $restore) { request in
            OperationPlanRestoreView(store: store, owner: request.owner, scope: request.scope) {
                restore = nil
            }
        }
        .onAppear { loadingGate.update(loading: isWaiting) }
        .onChange(of: isWaiting) { loadingGate.update(loading: $0) }
    }

    private func reviewRestore(_ scope: OperationPlanRestore, _ client: EbbClient) {
        if state.planRestoreRun?.planID != scope.planID { state.dismissPlanRestore() }
        restore = RestoreRequest(scope: scope, owner: client)
    }

    private var filters: some View {
        HStack(spacing: 18) {
            Picker("Receipts", selection: $state.filter) {
                ForEach(OperationHistoryFilter.allCases, id: \.self) { Text($0.title).tag($0) }
            }.pickerStyle(.segmented).labelsHidden().frame(width: 420)
            Spacer(minLength: 10)
            EbbSearchField(prompt: "Search loaded history", text: $state.query).frame(width: 270)
        }.padding(.horizontal, 24).frame(height: 53).disabled(store.client == nil)
    }

    @ViewBuilder private func listMessage(rows: [OperationReceipt]) -> some View {
        if rows.isEmpty && isWaiting {
            if loadingGate.isVisible { ProgressView("Reading cleanup history…").controlSize(.small) }
        } else if store.client == nil {
            EmptyState(title: "Cleanup history is offline", message: "Reconnect to see the recorded outcomes.", symbol: "externaldrive.badge.exclamationmark", background: .clear) {
                Button("Reconnect") { Task { await store.reconnect() } }.disabled(!store.canReconnect)
            }
        } else if rows.isEmpty {
            if state.phase.isFailure {
                EmptyState(title: "Couldn’t read cleanup history", message: "Use Refresh to try again.", symbol: "exclamationmark.circle", background: .clear) { EmptyView() }
            } else if state.filter != .all || !state.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                EmptyState(title: "No matching records", message: "Clear the filters to see the loaded records.", symbol: "magnifyingglass", background: .clear) {
                    Button("Clear filters") { state.filter = .all; state.query = "" }
                }
            } else if state.resultPlanID != nil {
                EmptyState(title: "No records from this cleanup loaded", message: "Refresh history or load older records if available.", symbol: "clock", background: .clear) { EmptyView() }
            } else {
                EmptyState(title: "No cleanup records yet", message: "Cleanup outcomes will appear here after you run a review.", symbol: "trash", background: .clear) { EmptyView() }
            }
        }
    }
    private func refresh() { guard let client = store.client else { return }; Task { await state.load(client: client, paged: store.engineCapabilities.contains("operation-pages-v1")) } }
    private func footer(shown: Int) -> some View {
        HStack(spacing: 12) {
            if case let .failed(error, needsRefresh) = state.phase {
                Text(needsRefresh ? "History needs a refresh" : "Older history couldn’t be loaded").foregroundStyle(EbbTheme.orange).help(error)
                Button(needsRefresh ? "Refresh" : "Try again") {
                    guard let client = store.client else { return }
                    Task { await state.load(client: client, paged: store.engineCapabilities.contains("operation-pages-v1"), older: !needsRefresh) }
                }.disabled(store.client == nil)
            } else {
                Text(summary(shown: shown))
            }
            if state.phase.loading && loadingGate.isVisible {
                ProgressView().controlSize(.mini).frame(width: 12, height: 12)
            }
            Spacer(minLength: 8)
            if state.legacyLimited {
                Text("Latest 500 available").help("This connection provides only the latest 500 receipts. Older history requires a newer background service.")
            } else if state.nextCursor != nil {
                Button("Load older") {
                    guard let client = store.client else { return }
                    Task { await state.load(client: client, paged: true, older: true) }
                }.disabled(state.phase.loading || state.phase.needsRefresh || store.client == nil)
            } else if !state.operations.isEmpty { Text("End of loaded history") }
        }.font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).padding(.horizontal, 24).frame(height: 44)
    }

    private func summary(shown: Int) -> String {
        if store.client == nil { return "Not connected" }
        if state.phase == .loadingOlder { return "Reading older records…" }
        if state.phase == .refreshing { return "Refreshing history…" }
        if state.resultPlanID != nil { return "\(shown.formatted()) \(shown == 1 ? "record" : "records") from this cleanup" }
        return "\(shown.formatted()) shown · \(state.operations.count.formatted()) loaded"
    }
}
