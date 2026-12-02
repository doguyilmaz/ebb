import EbbCore
import Foundation

extension ExploreState {
    func loadDirectory(client: EbbClient, query: DirectoryQuery) async {
        guard !Task.isCancelled, query.client == ObjectIdentifier(client), query.revision == directoryRevision else { return }
        let request = UUID()
        directoryRequest = request
        if directory.response(for: query) != nil { return }
        if let cached = scannedDirectories.first(where: { $0.query == query }) {
            await showDirectory(.scanned(cached.response), for: query, request: request)
            return
        }
        let previous = directory.latest.flatMap { query.sharesScope(with: $0.query) ? $0 : nil }
        let earlierFolder = previous.flatMap { $0.query.path != query.path ? $0 : nil }
        directory = .loading(previous: previous)
        do {
            let listing: DirectoryListing
            switch query.source {
            case .live(let filter, let limit):
                // Coalesce typing before enumerating a live directory.
                if !filter.isEmpty { try await Task.sleep(nanoseconds: 150_000_000) }
                let response: DirectoryResponse = try await client.get(DiskFormat.query("/directory",
                    ["path": query.path, "q": filter, "limit": String(limit)]))
                listing = .live(response)
            case .scanned:
                let response: ChildrenResponse = try await client.get(DiskFormat.query("/children",
                    ["path": query.path, "limit": "2000"]))
                listing = .scanned(response)
            }
            try Task.checkCancellation()
            guard directoryRequest == request else { return }
            guard listing.path == query.path else {
                directory = .failed(query, "The engine returned a different folder.", previous: earlierFolder)
                return
            }
            await showDirectory(listing, for: query, request: request)
        } catch EbbClientError.http(_, _, let code) where code == "scan-location-changed" {
            guard directoryRequest == request else { return }
            directory = Task.isCancelled ? .idle : .sourceChanged(query)
        } catch {
            guard directoryRequest == request else { return }
            directory = Task.isCancelled ? .idle : .failed(query, error.localizedDescription, previous: earlierFolder)
        }
    }

    private func showDirectory(_ listing: DirectoryListing, for query: DirectoryQuery, request: UUID) async {
        // A live response is already filtered by the engine. A saved listing can have a local filter.
        switch listing {
        case .scanned where !fileFilter(at: query.path).isEmpty: break
        default: await prepareFileTable(for: listing.items) { directoryRequest == request }
        }
        guard directoryRequest == request else { return }
        guard !Task.isCancelled else { directory = .idle; return }
        if case .scanned(let response) = listing {
            scannedDirectories.removeAll { $0.query == query }
            scannedDirectories.append((query, response))
            if scannedDirectories.count > 12 { scannedDirectories.removeFirst() }
        }
        directory = .loaded(query, listing)
    }

    func restoreDirectoryAfterCancelling(to query: DirectoryQuery) {
        directoryRequest = UUID()
        let previous = directory.latest.flatMap { query.canRetainRows(from: $0.query) || query == $0.query ? $0 : nil }
        if let previous, previous.query == query {
            if directory.response(for: query) == nil { directory = .loaded(query, previous.listing) }
        } else {
            // A filter change while opening the folder needs a fresh read.
            directory = .loading(previous: previous)
        }
    }

    func invalidateDirectory() {
        cachedFileRows = nil
        directoryRequest = UUID()
        directoryRevision &+= 1
        scannedDirectories.removeAll()
        directory = .idle
    }
}
