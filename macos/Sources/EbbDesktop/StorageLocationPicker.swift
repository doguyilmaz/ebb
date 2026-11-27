import AppKit
import Combine
import SwiftUI

struct StorageLocationPicker: View {
    @ObservedObject var store: EbbStore
    @StateObject private var state = StoragePickerState()
    @State private var reload = UUID()

    private var locationAdvice: String? {
        state.actionMessage ?? (state.selectedID == nil ? store.liveScan.notice?.locationFailure?.advice : nil)
    }

    var body: some View {
        StoragePickerPanel(phase: state.phase, selectedID: $state.selectedID, checking: state.checking,
            refreshing: state.refreshing, selectionReady: state.prepared != nil, unmountedVolumes: state.unmountedVolumes,
            unavailableIDs: state.unavailableIDs,
            actionMessage: locationAdvice, busy: store.working,
            refresh: { reload = UUID() }, cancel: { store.showStoragePicker = false },
            chooseFolder: { store.pendingStorageAction = .chooseFolder; store.showStoragePicker = false },
            scan: {
                guard let client = store.client, let selection = state.preparedSelection(client: client), !store.working else { return }
                store.pendingStorageAction = .scan(selection, client)
                store.showStoragePicker = false
            })
            .task(id: reload) {
                await state.load(client: store.client)
                if !Task.isCancelled { await state.inspectSelection(client: store.client) }
            }
            .task(id: state.selectedID) { await state.inspectSelection(client: store.client) }
            .onChange(of: store.client.map(ObjectIdentifier.init)) { _ in
                state.invalidate(); reload = UUID()
            }
            .onReceive(StorageVolumeEvent.publisher(in: NSWorkspace.shared.notificationCenter)) { event in
                switch event {
                case .unmounted(let mount): state.volumeUnmounted(at: mount)
                case .mounted(let mount):
                    if state.volumeMounted(at: mount) { reload = UUID() }
                }
            }
            .onDisappear { state.invalidate() }
    }
}
