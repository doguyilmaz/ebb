import EbbCore
import Foundation

extension ExploreState {
    func loadFiles(client: EbbClient, key: String, query: String) async throws {
        let request = UUID()
        filesRequest = request
        guard filesKey != key else { filesLoading = false; return }
        filesLoading = true
        defer { if filesRequest == request { filesLoading = false } }
        let response: FilesResponse = try await client.get(query)
        try Task.checkCancellation()
        guard filesRequest == request else { return }
        files = response.items
        filesKey = key
    }
}
