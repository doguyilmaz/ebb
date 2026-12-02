import EbbCore
import Foundation

extension ExploreState {
    func loadLargeFiles(client: EbbClient, query: LargeFilesQuery) async {
        guard !Task.isCancelled, ObjectIdentifier(client) == query.client else { return }
        let request = UUID()
        filesRequest = request
        if largeFiles.items(for: query) != nil { return }
        if let cachedLargeFiles, cachedLargeFiles.query == query {
            await showLargeFiles(cachedLargeFiles.items, for: query, request: request)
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
            await showLargeFiles(response.items, for: query, request: request)
        } catch {
            guard filesRequest == request else { return }
            largeFiles = Task.isCancelled ? .idle : .failed(query, error.localizedDescription)
        }
    }

    private func showLargeFiles(_ items: [FileItem], for query: LargeFilesQuery, request: UUID) async {
        if fileFilter(at: query.path).isEmpty {
            await prepareFileTable(for: items) { filesRequest == request }
        }
        guard filesRequest == request else { return }
        guard !Task.isCancelled else { largeFiles = .idle; return }
        cachedLargeFiles = (query, items)
        largeFiles = .ready(query, items)
    }

    func restoreLargeFilesAfterCancelling(to query: LargeFilesQuery) {
        filesRequest = UUID()
        if let cachedLargeFiles, cachedLargeFiles.query == query, largeFiles.items(for: query) == nil {
            largeFiles = .ready(query, cachedLargeFiles.items)
        }
    }

    func invalidateLargeFiles() {
        cachedFileRows = nil
        filesRequest = UUID()
        cachedLargeFiles = nil
        largeFiles = .idle
    }
}
