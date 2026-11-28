import AppKit
import Combine
import SwiftUI

struct StorageLocationPicker: View {
    @ObservedObject var store: EbbStore
    @StateObject private var state = StoragePickerState()
    @State private var reload = UUID()
    @State private var scanAttempt: StoragePickerState.ScanAttempt?

    private var locationAdvice: String? {
        state.actionMessage ?? (state.selectedID == nil ? store.liveScan.notice?.locationFailure?.advice : nil)
    }

    private var chooseSyncedFolder: (() -> Void)? {
        guard let owner = store.client, store.supportsKeepingScanFolder else { return nil }
        return { store.requestSyncedFolderChoice(using: owner) }
    }

    var body: some View {
        StoragePickerPanel(phase: state.phase, selectedID: $state.selectedID, checking: state.checking,
            refreshing: state.refreshing, selectionReady: state.prepared != nil, unmountedVolumes: state.unmountedVolumes,
            unavailableLocations: state.unavailableLocations, missingSelection: state.missingSelection,
            actionMessage: locationAdvice, busy: store.working,
            refresh: { reload = UUID() }, cancel: { store.showStoragePicker = false },
            chooseFolder: { store.pendingStorageAction = .chooseFolder; store.showStoragePicker = false },
            chooseSyncedFolder: chooseSyncedFolder,
            scan: {
                guard !store.working else { return }
                scanAttempt = state.scanAttempt(client: store.client)
            }, scopeSelection: $state.scope)
            .task(id: reload) {
                await state.load(client: store.client)
                if !Task.isCancelled { await state.inspectSelection(client: store.client) }
            }
            .task(id: state.selectedID) { await state.inspectSelection(client: store.client) }
            .task(id: scanAttempt?.id) { [attempt = scanAttempt] in
                guard let attempt, store.showStoragePicker, store.client === attempt.client, !store.working,
                      let selection = await state.confirmSelection(attempt), !Task.isCancelled,
                      store.showStoragePicker, store.client === attempt.client, !store.working,
                      state.preparedSelection(client: attempt.client) == selection else { return }
                store.pendingStorageAction = .scan(selection, attempt.client)
                store.showStoragePicker = false
            }
            .onChange(of: state.selectedID) { _ in scanAttempt = nil }
            .onChange(of: store.client.map(ObjectIdentifier.init)) { _ in
                scanAttempt = nil
                state.invalidate(); reload = UUID()
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                guard state.retireChecksAfterActivation(client: store.client) else { return }
                scanAttempt = nil
                reload = UUID()
            }
            .onReceive(StorageVolumeEvent.publisher(in: NSWorkspace.shared.notificationCenter)) { event in
                switch event {
                case .unmounted(let mount):
                    state.volumeUnmounted(at: mount)
                    return
                case .mounted(let mount):
                    guard state.volumeMounted(at: mount) else { return }
                case .woke:
                    state.retireChecksForRefresh()
                }
                scanAttempt = nil
                reload = UUID()
            }
            .onDisappear { state.invalidate() }
    }
}
