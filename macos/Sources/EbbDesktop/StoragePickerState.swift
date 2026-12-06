import EbbCore
import SwiftUI

@MainActor
final class StoragePickerState: ObservableObject {
    struct ScanAttempt: Identifiable {
        let id: UUID
        let client: EbbClient
        let selection: StorageSelection
    }

    @Published private(set) var phase: StoragePickerPhase = .loading
    @Published var scope: StoragePickerScope = .all {
        didSet {
            if let selected, !scope.includes(selected) { selectedID = nil }
        }
    }
    @Published var selectedID: String? {
        didSet {
            if oldValue != selectedID {
                selectionRequest = UUID()
                capturedSelection = nil; prepared = nil; checking = false; actionMessage = nil
                missingSelection = nil
            }
        }
    }
    @Published private(set) var prepared: StorageSelection?
    @Published private(set) var checking = false
    @Published private(set) var refreshing = false
    @Published private(set) var actionMessage: String?
    @Published private(set) var unmountedVolumes: Set<String> = []
    @Published private(set) var unavailableLocations: [String: StoragePickerAvailability] = [:]
    @Published private(set) var missingSelection: StoragePickerSource?
    private var request = UUID()
    private var selectionRequest = UUID()
    // Retain the selected root identity across list refreshes. The catalog's
    // folder observation contains only a device and inode.
    private var capturedSelection: StorageSelection?
    private var unmountedDuringRead: Set<String> = []
    private weak var sourceClient: EbbClient?

    var selected: StoragePickerSource? { phase.sources.first { $0.id == selectedID } ?? missingSelection }

    func load(client: EbbClient?) async {
        let current = UUID(); request = current
        selectionRequest = UUID()
        unmountedDuringRead.removeAll()
        let previous = sourceClient === client ? selected : nil
        let previousCatalog = sourceClient === client ? phase.catalog : nil
        if sourceClient !== client { phase = .loading; selectedID = nil; unmountedVolumes = []; unavailableLocations = [:] }
        else if previousCatalog == nil { phase = .loading }
        sourceClient = client
        actionMessage = nil; checking = false; refreshing = true; prepared = nil
        defer { if request == current { refreshing = false } }
        guard let client else { selectedID = nil; phase = .disconnected; unmountedVolumes = []; unavailableLocations = [:]; return }
        do {
            let loaded = try await read(client)
            try Task.checkCancellation()
            guard request == current else { return }
            // A reply begun before an eject may still describe the old mount.
            let sources = loaded.sources
            // A volume absent from a fresh catalog can still return later.
            let listedMounts = Set(loaded.catalog?.disks.map(\.path) ?? [])
            let absentMounts = unmountedVolumes.subtracting(listedMounts)
            unmountedVolumes = unmountedDuringRead.union(absentMounts)
            unavailableLocations = [:]
            phase = loaded
            if let previous, selectedID == previous.id {
                if let current = sources.first(where: { $0.id == previous.id }) {
                    missingSelection = nil
                    if current.canScan, !previous.matchesCurrent(current), !current.matchesBinding(capturedSelection) {
                        selectedID = nil
                        actionMessage = "This location changed. Select it again after checking the details."
                    }
                } else if capturedSelection != nil {
                    missingSelection = previous
                } else {
                    selectedID = nil
                    actionMessage = "This location is no longer listed. Reconnect it or choose another location."
                }
            } else if !sources.contains(where: { $0.id == selectedID }) { selectedID = nil }
        } catch {
            guard !Task.isCancelled, request == current else { return }
            if let previousCatalog { phase = .retained(previousCatalog, refreshError: error.localizedDescription) }
            else { selectedID = nil; phase = .failed(error.localizedDescription) }
        }
    }

    // Run when a row is selected. A choice owns a descriptor/volume identity
    // before the user starts scanning; it is never replaced at scan admission.
    func inspectSelection(client: EbbClient?) async {
        _ = await verifySelection(client: client, confirming: nil)
    }

    func scanAttempt(client: EbbClient?) -> ScanAttempt? {
        guard let client, let selection = preparedSelection(client: client) else { return nil }
        return ScanAttempt(id: selectionRequest, client: client, selection: selection)
    }

    func confirmSelection(_ attempt: ScanAttempt) async -> StorageSelection? {
        guard attempt.id == selectionRequest, preparedSelection(client: attempt.client) == attempt.selection else { return nil }
        return await verifySelection(client: attempt.client, confirming: attempt.selection)
    }

    private func verifySelection(client: EbbClient?, confirming original: StorageSelection?) async -> StorageSelection? {
        guard phase.canVerifySelection, !checking, !refreshing, let selected, selected.canScan,
              isListed(selected), let client, sourceClient === client else { return nil }
        let binding = original ?? capturedSelection
        let expectedRoot = binding?.identity ?? selected.rootIdentity
        let expectedObject = original?.objectIdentity ?? selected.objectIdentity
        let current = UUID(); selectionRequest = current
        checking = true; actionMessage = nil; prepared = nil
        defer { if selectionRequest == current { checking = false } }
        do {
            let request = StorageSelectionRequest(path: selected.path, expectedObjectIdentity: expectedObject,
                expectedRootIdentity: expectedRoot, reportLocationReason: true, requireReadable: true)
            let captured: StorageSelection = try await client.post("/storage/selection", body: request, timeout: 12)
            try Task.checkCancellation()
            guard selectionRequest == current else { return nil }
            guard captured.path == selected.path, !captured.identity.isEmpty, captured.identity.utf8.count <= 160 else {
                actionMessage = "This location couldn’t be verified. Refresh and choose it again."
                return nil
            }
            if let expectedRoot, captured.identity != expectedRoot {
                selectedID = nil
                actionMessage = "This location changed. Refresh and choose it again."
                return nil
            }
            if let expectedObject, captured.objectIdentity != expectedObject {
                actionMessage = "This location couldn’t be verified. Update the background service, then refresh."
                return nil
            }
            guard captured.readable == true else {
                actionMessage = "The background service couldn’t confirm read access. Update it, then refresh locations."
                return nil
            }
            let verified = binding ?? captured
            capturedSelection = verified
            prepared = verified
            return verified
        } catch {
            guard !Task.isCancelled, selectionRequest == current else { return nil }
            if case EbbClientError.http(let status, _, _) = error, status == 404 || status == 405 {
                actionMessage = "Update the background service to scan this location."
            } else if case EbbClientError.http(_, _, let code) = error, code == "scan-location-changed" {
                selectedID = nil
                actionMessage = "This location changed. Refresh and choose it again."
            } else if case EbbClientError.http(_, _, let code) = error,
                      code == "scan-location-unavailable" || ScanLocationFailure(code: code) != nil {
                unavailableLocations[selected.id] = ScanLocationFailure(code: code).map(StoragePickerAvailability.diagnosed) ?? .unavailable
            } else { actionMessage = "Couldn’t verify this location. Check access, then refresh and try again." }
            return nil
        }
    }

    func preparedSelection(client: EbbClient?) -> StorageSelection? {
        guard phase.canVerifySelection, !checking, !refreshing, let client, sourceClient === client,
              let selected, isListed(selected),
              let prepared, selected.path == prepared.path else { return nil }
        return prepared
    }

    private func isListed(_ source: StoragePickerSource) -> Bool {
        scope.includes(source) && missingSelection == nil &&
            source.availability(unmountedVolumes: unmountedVolumes, unavailableLocations: unavailableLocations) == .listed
    }

    func volumeUnmounted(at mount: String) {
        guard mount.hasPrefix("/"), mount != "/" else { return }
        if refreshing { unmountedDuringRead.insert(mount) }
        guard phase.sources.contains(where: { $0.isOnVolume(mount) }), !unmountedVolumes.contains(mount) else { return }
        unmountedVolumes.insert(mount)
        if selected?.isOnVolume(mount) == true {
            selectionRequest = UUID()
            prepared = nil
            checking = false
        }
    }

    func shouldRefreshAfterMount(at mount: String) -> Bool {
        guard mount.hasPrefix("/"), mount != "/" else { return false }
        if unmountedVolumes.contains(mount) || unmountedDuringRead.contains(mount) { return true }
        guard let listed = phase.catalog?.disks.first(where: { $0.path == mount }) else { return true }
        if !listed.boot, selected?.isOnVolume(mount) == true, prepared != nil || checking || refreshing { return true }
        return phase.sources.contains { unavailableLocations[$0.id] != nil && $0.isOnVolume(mount) }
    }

    func volumeMounted(at mount: String) -> Bool {
        guard shouldRefreshAfterMount(at: mount) else { return false }
        retireChecksForRefresh()
        return true
    }

    func retireChecksAfterActivation(client: EbbClient?) -> Bool {
        guard let client, sourceClient === client, let selected else { return false }
        if case .disk(let disk) = selected, disk.boot { return false }
        retireChecksForRefresh()
        return true
    }

    func retireChecksForRefresh() {
        // Retire older reads and verification before the new SwiftUI task starts.
        request = UUID()
        selectionRequest = UUID()
        prepared = nil
        checking = false
        refreshing = true
    }

    func invalidate() {
        request = UUID(); selectionRequest = UUID()
        checking = false; refreshing = false; capturedSelection = nil; prepared = nil
        missingSelection = nil
    }

    private func read(_ client: EbbClient) async throws -> StoragePickerPhase {
        do {
            let catalog: StorageLocationCatalog = try await client.get("/storage/locations", timeout: 12)
            return .ready(catalog, legacy: false)
        } catch EbbClientError.http(let status, _, _) where status == 404 {
            let disks: [MountedDisk] = try await client.get("/volumes", timeout: 12)
            return .ready(.init(checkedAt: "", disks: disks, folders: [], issues: [], truncated: false), legacy: true)
        }
    }
}
