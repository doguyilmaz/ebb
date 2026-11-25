import EbbCore
import SwiftUI

@MainActor
final class StoragePickerState: ObservableObject {
    @Published private(set) var phase: StoragePickerPhase = .loading
    @Published var selectedID: String? {
        didSet {
            if oldValue != selectedID { selectionRequest = UUID(); prepared = nil; checking = false; actionMessage = nil }
        }
    }
    @Published private(set) var prepared: StorageSelection?
    @Published private(set) var checking = false
    @Published private(set) var refreshing = false
    @Published private(set) var actionMessage: String?
    private var request = UUID()
    private var selectionRequest = UUID()
    private weak var sourceClient: EbbClient?

    var selected: StoragePickerSource? { phase.sources.first { $0.id == selectedID } }

    func load(client: EbbClient?) async {
        let current = UUID(); request = current
        selectionRequest = UUID()
        let previous = sourceClient === client ? selected : nil
        if sourceClient !== client { phase = .loading; selectedID = nil }
        else if case .ready = phase { /* Keep rows, detail and scroll position while refreshing. */ }
        else { phase = .loading }
        sourceClient = client
        actionMessage = nil; checking = false; refreshing = true; prepared = nil
        defer { if request == current { refreshing = false } }
        guard let client else { selectedID = nil; phase = .disconnected; return }
        do {
            let loaded = try await read(client)
            try Task.checkCancellation()
            guard request == current else { return }
            phase = loaded
            if let previous, !loaded.sources.contains(where: { previous.matchesCurrent($0) }) {
                selectedID = nil
                actionMessage = "This location changed. Select it again after checking the details."
            } else if !loaded.sources.contains(where: { $0.id == selectedID }) { selectedID = nil }
        } catch {
            guard !Task.isCancelled, request == current else { return }
            selectedID = nil; phase = .failed(error.localizedDescription)
        }
    }

    // Run when a row is selected. A choice owns a descriptor/volume identity
    // before the user starts scanning; it is never replaced at scan admission.
    func inspectSelection(client: EbbClient?) async {
        guard !checking, !refreshing, let selected, selected.canScan, let client, sourceClient === client else { return }
        let current = UUID(); selectionRequest = current
        checking = true; actionMessage = nil; prepared = nil
        defer { if selectionRequest == current { checking = false } }
        do {
            let fresh: StoragePickerSource
            if selected.rootIdentity != nil {
                fresh = selected
            } else {
                let loaded = try await read(client)
                try Task.checkCancellation()
                guard selectionRequest == current else { return }
                phase = loaded
                guard let match = loaded.sources.first(where: { $0.id == selected.id }), selected.matchesCurrent(match) else {
                    selectedID = nil
                    actionMessage = "This location changed. Select it again after checking the details."
                    return
                }
                fresh = match
            }
            let request = StorageSelectionRequest(path: fresh.path, expectedObjectIdentity: fresh.objectIdentity,
                expectedRootIdentity: fresh.rootIdentity)
            let captured: StorageSelection = try await client.post("/storage/selection", body: request, timeout: 12)
            try Task.checkCancellation()
            guard selectionRequest == current else { return }
            guard captured.path == fresh.path, !captured.identity.isEmpty, captured.identity.count <= 160 else {
                actionMessage = "This location couldn’t be verified. Refresh and choose it again."
                return
            }
            if let expected = fresh.rootIdentity, captured.identity != expected {
                selectedID = nil
                actionMessage = "This disk changed. Refresh and choose it again."
                return
            }
            if let expected = fresh.objectIdentity, captured.objectIdentity != expected {
                actionMessage = "This location couldn’t be verified. Update the background service, then refresh."
                return
            }
            prepared = captured
        } catch {
            guard !Task.isCancelled, selectionRequest == current else { return }
            if case EbbClientError.http(let status, _, _) = error, status == 404 || status == 405 {
                actionMessage = "Update the background service to scan this location."
            } else if case EbbClientError.http(_, _, let code) = error, code == "scan-location-changed" {
                selectedID = nil
                actionMessage = "This location changed. Refresh and choose it again."
            } else if case EbbClientError.http(_, _, let code) = error, code == "scan-location-unavailable" {
                selectedID = nil
                actionMessage = "This location is unavailable. Reconnect the disk or check folder access, then refresh."
            } else { actionMessage = "Couldn’t verify this location. Check access, then refresh and try again." }
        }
    }

    func preparedSelection(client: EbbClient?) -> StorageSelection? {
        guard !checking, !refreshing, let client, sourceClient === client, let selected, let prepared, selected.path == prepared.path else { return nil }
        return prepared
    }

    func invalidate() { request = UUID(); selectionRequest = UUID(); checking = false; refreshing = false; prepared = nil }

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
