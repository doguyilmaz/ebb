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
    @Published var scope: PaletteScope = .all {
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
    private var request = UUID()
    private var diskRequest = UUID()

    private func invalidateSearch() {
        request = UUID()
        files = []
        selectedID = nil
        searching = scope.searchesFiles && query.trimmingCharacters(in: .whitespacesAndNewlines).count > 1
        error = nil
    }

    func selection(in commands: [PaletteCommand]) -> String? {
        commands.first(where: { $0.id == selectedID })?.id ?? commands.first?.id
    }

    func move(_ direction: Int, in commands: [PaletteCommand]) {
        guard !commands.isEmpty else { selectedID = nil; return }
        let current = commands.firstIndex(where: { $0.id == selection(in: commands) }) ?? 0
        selectedID = commands[min(max(0, current + direction), commands.count - 1)].id
    }

    func search(client: EbbClient?, hasScan: Bool) async {
        let current = UUID()
        request = current
        files = []
        error = nil
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard scope.searchesFiles, term.count > 1, hasScan else { searching = false; return }
        guard let client else {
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
