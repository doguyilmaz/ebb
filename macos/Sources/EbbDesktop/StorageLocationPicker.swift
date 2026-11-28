import AppKit
import Combine
import EbbCore
import SwiftUI

struct StorageLocationPicker: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var live: LiveScanState
    @StateObject private var state = StoragePickerState()
    @State private var reload = UUID()
    @State private var scanAttempt: StoragePickerState.ScanAttempt?
    @State private var recovering: Meta?

    init(store: EbbStore) {
        self.store = store
        live = store.liveScan
        _recovering = State(initialValue: store.currentSavedLocationIssue == nil ? nil : store.status?.last)
    }

    private var recovery: StoragePickerRecovery? {
        guard let owner = store.client, let saved = store.status?.last else { return nil }
        let issue = store.currentSavedLocationIssue
        guard issue != nil || recovering == saved else { return nil }
        let canCheck = issue?.canRecheck == true && store.engineCapabilities.contains("bound-scan-root-v1")
        return StoragePickerRecovery(root: saved.root, issue: issue, checking: live.checkingSavedLocation,
            busy: store.working, recheck: canCheck ? {
                guard store.showStoragePicker, store.client === owner, store.status?.last == saved,
                      store.currentSavedLocationIssue == issue, !store.working else { return }
                store.recheckSavedLocation()
            } : nil, rescan: issue?.failure == .remounted ? {
                guard store.showStoragePicker, store.client === owner, store.status?.last == saved,
                      store.currentSavedLocationIssue == issue, !store.working, !live.checkingSavedLocation else { return }
                store.pendingStorageAction = .rescanRemounted(saved, owner)
                store.showStoragePicker = false
            } : nil, close: {
                guard store.client === owner, store.status?.last == saved else { return }
                store.showStoragePicker = false
                store.section = .overview
            })
    }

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
            refresh: {
                state.retireChecksForRefresh()
                scanAttempt = nil
                reload = UUID()
            }, cancel: { store.showStoragePicker = false },
            chooseFolder: { store.pendingStorageAction = .chooseFolder; store.showStoragePicker = false },
            chooseSyncedFolder: chooseSyncedFolder,
            scan: {
                guard !store.working else { return }
                scanAttempt = state.scanAttempt(client: store.client)
            }, recovery: recovery, scopeSelection: $state.scope)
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
                recovering = store.currentSavedLocationIssue == nil ? nil : store.status?.last
                state.invalidate(); reload = UUID()
            }
            .onChange(of: live.savedLocationIssue) { issue in
                if let saved = store.status?.last, issue?.root == saved.root { recovering = saved }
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
