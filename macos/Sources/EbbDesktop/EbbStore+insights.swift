import EbbCore
import Foundation

extension EbbStore {
    func loadInsights(client: EbbClient, request: UUID) async -> Bool {
        sourcePhase = .loading; packagePhase = .loading
        async let graph = readSourceGraph(client: client, request: request)
        async let inventory = readPackageInventory(client: client, request: request)
        let results = await (graph, inventory)
        if self.client === client, pages.request == request {
            if sourcePhase.isLoading { sourcePhase = sources == nil ? .unloaded : .ready }
            if packagePhase.isLoading { packagePhase = packages == nil ? .unloaded : .ready }
        }
        return results.0 && results.1
    }
    private func readSourceGraph(client: EbbClient, request: UUID) async -> Bool {
        do {
            let graph: SourceGraph = try await client.get("/sources")
            guard ownsInsights(client: client, request: request) else { return false }
            sources = graph; sourcePhase = .ready
            return true
        } catch {
            if ownsInsights(client: client, request: request) { sourcePhase = .failed(error.localizedDescription) }
            return false
        }
    }
    private func readPackageInventory(client: EbbClient, request: UUID) async -> Bool {
        do {
            let inventory: PackageInventory = try await client.get("/packages")
            guard ownsInsights(client: client, request: request) else { return false }
            packages = inventory; packagePhase = .ready
            return true
        } catch {
            if ownsInsights(client: client, request: request) { packagePhase = .failed(error.localizedDescription) }
            return false
        }
    }
    private func ownsInsights(client: EbbClient, request: UUID) -> Bool {
        self.client === client && pages.request == request && section == .sources && !Task.isCancelled
    }
}
