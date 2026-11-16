import EbbCore
import SwiftUI

@MainActor
final class StoragePickerState: ObservableObject {
    @Published private(set) var phase: StoragePickerPhase = .loading
    @Published var selectedID: String?
    @Published private(set) var checking = false
    @Published private(set) var refreshing = false
    @Published private(set) var actionMessage: String?
    private var request = UUID()
    private weak var sourceClient: EbbClient?

    var selected: StoragePickerSource? { phase.sources.first { $0.id == selectedID } }

    func load(client: EbbClient?) async {
        let current = UUID(); request = current
        let previous = sourceClient === client ? selected : nil
        if sourceClient !== client { phase = .loading; selectedID = nil }
        else if case .ready = phase { /* Keep rows, detail and scroll position while refreshing. */ }
        else { phase = .loading }
        sourceClient = client
        actionMessage = nil; checking = false; refreshing = true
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

    // Refresh before handing a path to the existing read-only scan flow. This
    // rejects stale catalog choices; it is not atomic scan-root binding.
    func prepareSelection(client: EbbClient?) async -> String? {
        guard !checking, !refreshing, let selected, selected.canScan, let client else { return nil }
        let current = UUID(); request = current
        checking = true; actionMessage = nil
        defer { if request == current { checking = false } }
        do {
            let loaded = try await read(client)
            try Task.checkCancellation()
            guard request == current else { return nil }
            phase = loaded
            guard let fresh = loaded.sources.first(where: { $0.id == selected.id }), selected.matchesCurrent(fresh) else {
                selectedID = nil
                actionMessage = "This location changed. Select it again after checking the details."
                return nil
            }
            return fresh.path
        } catch {
            guard !Task.isCancelled, request == current else { return nil }
            actionMessage = "Couldn’t recheck this location. Refresh and try again."
            return nil
        }
    }

    func invalidate() { request = UUID(); checking = false; refreshing = false }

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
