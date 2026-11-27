import EbbCore
import SwiftUI

@MainActor
final class PaletteSearchState: ObservableObject {
    @Published var query = "" {
        didSet {
            guard oldValue != query else { return }
            invalidateSearch()
        }
    }
    @Published var scope: PaletteScope {
        didSet {
            guard oldValue != scope else { return }
            invalidateSearch()
        }
    }
    @Published var selectedID: String?
    @Published private(set) var files: [FileItem] = []
    @Published private(set) var disks: DiskShortcuts?
    @Published private(set) var searching = false
    @Published private(set) var error: String?
    private var resultSource: SavedScanSource?
    private var request = UUID()
    private var diskRequest = UUID()

    init(scope: PaletteScope = .all) { self.scope = scope }

    private func invalidateSearch() {
        retireFileResults()
        selectedID = nil
        searching = scope.searchesFiles && query.trimmingCharacters(in: .whitespacesAndNewlines).count > 1
    }

    func retireFileResults() {
        request = UUID()
        files = []
        resultSource = nil
        if selectedID?.hasPrefix("path:") == true { selectedID = nil }
        searching = false
        error = nil
    }

    func retireConnection() {
        retireFileResults()
        diskRequest = UUID()
        disks = nil
        if selectedID?.hasPrefix("disk:") == true { selectedID = nil }
    }

    func reset() {
        retireConnection()
        query = ""
        scope = .all
        selectedID = nil
    }

    func selection(in commands: [PaletteCommand]) -> String? {
        commands.first(where: { $0.id == selectedID })?.id ?? commands.first?.id
    }

    func move(_ direction: Int, in commands: [PaletteCommand]) {
        guard !commands.isEmpty else { selectedID = nil; return }
        let current = commands.firstIndex(where: { $0.id == selection(in: commands) }) ?? 0
        selectedID = commands[min(max(0, current + direction), commands.count - 1)].id
    }

    func files(from source: SavedScanSource) -> [FileItem] {
        resultSource == source ? files : []
    }

    func search(source: SavedScanSource) async {
        guard !Task.isCancelled else { return }
        // A completed search describes the immutable saved scan. Keep its
        // exact rows and selection when a new panel opens over the same scan.
        if resultSource == source { return }
        let current = UUID()
        request = current
        if resultSource != source, selectedID?.hasPrefix("path:") == true { selectedID = nil }
        files = []
        resultSource = nil
        error = nil
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard scope.searchesFiles, term.count > 1, let scan = source.scan else { searching = false; return }
        guard let client = source.client else {
            searching = false
            error = "The background service is not connected."
            return
        }
        searching = true
        defer { if request == current { searching = false } }
        do {
            let result: SearchResponse = try await client.get(DiskFormat.query("/search", ["q": term, "limit": "30"]))
            try Task.checkCancellation()
            guard request == current else { return }
            if let responseScan = result.scanId, responseScan != scan.id {
                error = "The scan changed while searching. Try again for results from the current scan."
                return
            }
            resultSource = source
            files = result.items
        } catch is CancellationError {
        } catch {
            if request == current, !Task.isCancelled { self.error = error.localizedDescription }
        }
    }

    func loadDisks(client: EbbClient?) async {
        guard !Task.isCancelled else { return }
        let current = UUID()
        diskRequest = current
        if disks?.owner !== client { disks = nil }
        guard let client else { return }
        let result = try? await DiskShortcuts.load(from: client)
        if !Task.isCancelled, diskRequest == current { disks = result }
    }
}
