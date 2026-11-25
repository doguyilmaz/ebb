import AppKit
import Combine
import SwiftUI

struct StorageLocationPicker: View {
    @ObservedObject var store: EbbStore
    @StateObject private var state = StoragePickerState()
    @State private var reload = UUID()

    var body: some View {
        StoragePickerPanel(phase: state.phase, selectedID: $state.selectedID, checking: state.checking,
            refreshing: state.refreshing, selectionReady: state.prepared != nil, unmountedVolumes: state.unmountedVolumes,
            actionMessage: state.actionMessage, busy: store.working,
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
            .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didUnmountNotification)
                .receive(on: DispatchQueue.main)
                .compactMap { $0.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL }
                .filter(\.isFileURL).map(\.path)) { state.volumeUnmounted(at: $0) }
            .onDisappear { state.invalidate() }
    }
}
