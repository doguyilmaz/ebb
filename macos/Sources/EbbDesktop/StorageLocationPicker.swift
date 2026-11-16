import SwiftUI

struct StorageLocationPicker: View {
    @ObservedObject var store: EbbStore
    @StateObject private var state = StoragePickerState()
    @State private var reload = UUID()
    @State private var selectionTask: Task<Void, Never>?

    var body: some View {
        StoragePickerPanel(phase: state.phase, selectedID: $state.selectedID, checking: state.checking,
            refreshing: state.refreshing, actionMessage: state.actionMessage, busy: store.working,
            refresh: { reload = UUID() }, cancel: { store.showStoragePicker = false },
            chooseFolder: { store.pendingStorageAction = .chooseFolder; store.showStoragePicker = false },
            scan: {
                selectionTask?.cancel()
                let client = store.client
                selectionTask = Task {
                    guard let path = await state.prepareSelection(client: client), !Task.isCancelled,
                          let client, store.client === client, !store.working else { return }
                    store.pendingStorageAction = .scan(path, client)
                    store.showStoragePicker = false
                }
            })
            .task(id: reload) { await state.load(client: store.client) }
            .onChange(of: store.client.map(ObjectIdentifier.init)) { _ in
                selectionTask?.cancel(); state.invalidate(); reload = UUID()
            }
            .onDisappear { selectionTask?.cancel(); state.invalidate() }
    }
}
