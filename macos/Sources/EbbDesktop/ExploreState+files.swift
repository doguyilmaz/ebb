import EbbCore
import Foundation

extension ExploreState {
    func loadLargeFiles(client: EbbClient, query: LargeFilesQuery) async {
        guard !Task.isCancelled, ObjectIdentifier(client) == query.client else { return }
        let request = UUID()
        filesRequest = request
        if largeFiles.items(for: query) != nil { return }
        if let cachedLargeFiles, cachedLargeFiles.query == query {
            largeFiles = .ready(query, cachedLargeFiles.items)
            return
        }
        largeFiles = .reading(query)
        do {
            let response: FilesResponse = try await client.get(query.endpoint)
            try Task.checkCancellation()
            guard filesRequest == request else { return }
            guard response.path == query.path else {
                largeFiles = .failed(query, "The engine returned a different folder.")
                return
            }
            cachedLargeFiles = (query, response.items)
            largeFiles = .ready(query, response.items)
        } catch {
            guard filesRequest == request else { return }
            largeFiles = Task.isCancelled ? .idle : .failed(query, error.localizedDescription)
        }
    }

    func restoreLargeFilesAfterCancelling(to query: LargeFilesQuery) {
        filesRequest = UUID()
        if let cachedLargeFiles, cachedLargeFiles.query == query, largeFiles.items(for: query) == nil {
            largeFiles = .ready(query, cachedLargeFiles.items)
        }
    }

    func invalidateLargeFiles() {
        filesRequest = UUID()
        cachedLargeFiles = nil
        largeFiles = .idle
    }
}
