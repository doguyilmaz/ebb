import SwiftUI

struct ActivityView: View {
    @ObservedObject var store: EbbStore
    @ObservedObject var state: OperationHistoryState
    @StateObject private var loadingGate = DelayedLoadingGate()
    init(store: EbbStore) { self.store = store; self.state = store.operationHistory }
    private var isWaiting: Bool { state.phase.loading || store.loading }
    var body: some View {
        let rows = state.listing
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 24) {
                VStack(alignment: .leading, spacing: 7) {
                    Text("Removed files").font(.system(size: 23, weight: .semibold))
                    Text("A record of your cleanups. Select an item to see what happened or put it back.")
                        .font(.system(size: 14)).foregroundStyle(EbbTheme.muted)
                }
                Spacer(minLength: 0)
                Button { refresh() } label: { Image(systemName: "arrow.clockwise") }.help("Refresh cleanup history").accessibilityLabel("Refresh cleanup history")
                    .disabled(state.phase.loading || store.client == nil)
            }.padding(.horizontal, 22).padding(.top, 20).padding(.bottom, 18)
            HStack(spacing: 18) {
                Picker("Receipts", selection: $state.filter) {
                    ForEach(OperationHistoryFilter.allCases, id: \.self) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented).labelsHidden().frame(width: 420)
                Spacer(minLength: 10)
                EbbSearchField(prompt: "Search loaded history", text: $state.query).frame(width: 270)
            }.padding(.horizontal, 22).padding(.bottom, 16)
            Divider().opacity(0.5)
            HStack(spacing: 0) {
                NativeOperationHistory(rows: rows, state: state, contextKey: state.contextKey, reveal: { store.reveal($0) })
                    .disabled(store.client == nil)
                    .overlay {
                        if state.operations.isEmpty && isWaiting {
                            if loadingGate.isVisible { ProgressView("Reading cleanup history…").controlSize(.small) }
                        }
                        else if store.client == nil {
                            VStack(spacing: 12) {
                                Text("Connect to read cleanup history.").font(.system(size: 15, weight: .medium))
                                Button("Reconnect") { Task { await store.reconnect() } }.disabled(store.cleaning || store.busyAction != nil)
                            }
                        } else if state.operations.isEmpty {
                            Text(state.phase.isFailure ? "Cleanup history couldn’t be read." : "Nothing cleaned yet. Your receipts will appear here.")
                                .font(.system(size: 14)).foregroundStyle(EbbTheme.muted).multilineTextAlignment(.center).padding(30)
                        } else if rows.isEmpty {
                            Text("No loaded receipts match this filter.").font(.system(size: 14)).foregroundStyle(EbbTheme.muted)
                        }
                    }
                Rectangle().fill(EbbTheme.line).frame(width: 1)
                OperationReceiptInspector(store: store, receipt: rows.first { $0.id == state.selectedID }, loading: state.phase.loading).frame(width: 350)
            }.frame(maxHeight: .infinity)
            Divider().opacity(0.5)
            footer(shown: rows.count)
        }
        .onAppear { loadingGate.update(loading: isWaiting) }
        .onChange(of: isWaiting) { loadingGate.update(loading: $0) }
    }
    private func refresh() { guard let client = store.client else { return }; Task { await state.load(client: client, paged: store.engineCapabilities.contains("operation-pages-v1")) } }
    private func footer(shown: Int) -> some View {
        HStack(spacing: 12) {
            ZStack {
                if state.phase.loading && loadingGate.isVisible { ProgressView().controlSize(.mini) }
            }.frame(width: 12, height: 12)
            if case let .failed(error, needsRefresh) = state.phase {
                Text(needsRefresh ? "History needs a refresh" : "Older history couldn’t be loaded").foregroundStyle(EbbTheme.orange).help(error)
                Button(needsRefresh ? "Refresh" : "Try again") {
                    guard let client = store.client else { return }
                    Task { await state.load(client: client, paged: store.engineCapabilities.contains("operation-pages-v1"), older: !needsRefresh) }
                }.disabled(store.client == nil)
            } else {
                Text(state.phase == .loadingOlder ? "Reading older receipts…" : state.phase == .refreshing ? "Refreshing history…" : "\(shown.formatted()) shown · \(state.operations.count.formatted()) loaded")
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
        }.font(.system(size: 13)).foregroundStyle(EbbTheme.muted).padding(.horizontal, 22).frame(height: 44)
    }
}
