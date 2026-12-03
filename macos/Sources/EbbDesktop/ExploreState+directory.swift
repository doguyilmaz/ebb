import EbbCore
import Foundation

extension ExploreState {
    // Start the requested live read while SwiftUI mounts the table. Only the
    // table can accept its result, after matching the full query and folder.
    func beginDirectoryEntryRead(client: EbbClient, query: DirectoryQuery) {
        cancelDirectoryEntryRead()
        guard case .live = query.source, directory.response(for: query) == nil,
              !query.isFilterEdit(after: requestedDirectory) else { return }
        let endpoint = query.endpoint
        directoryEntryRead = (query, Task.detached(priority: .userInitiated) {
            try await client.get(endpoint, as: DirectoryResponse.self)
        })
    }

    func cancelDirectoryEntryRead() {
        directoryEntryRead?.task.cancel()
        directoryEntryRead = nil
    }

    func loadDirectory(client: EbbClient, query: DirectoryQuery) async {
        guard !Task.isCancelled, query.client == ObjectIdentifier(client), query.revision == directoryRevision else { return }
        if directoryEntryRead?.query != query { cancelDirectoryEntryRead() }
        let debounce = query.isFilterEdit(after: requestedDirectory)
        requestedDirectory = query
        let request = UUID()
        directoryRequest = request
        if directory.response(for: query) != nil { return }
        if let cached = scannedDirectories.first(where: { $0.query == query }) {
            await showDirectory(.scanned(cached.response), for: query, request: request)
            return
        }
        let previous = directory.latest.flatMap { query.sharesScope(with: $0.query) ? $0 : nil }
        let earlierFolder = previous.flatMap { !FilePathKey.matches($0.query.path, query.path) ? $0 : nil }
        directory = .loading(previous: previous)
        do {
            let listing: DirectoryListing
            switch query.source {
            case .live:
                if let read = directoryEntryRead {
                    directoryEntryRead = nil
                    let response = try await withTaskCancellationHandler {
                        try await read.task.value
                    } onCancel: {
                        read.task.cancel()
                    }
                    listing = .live(response)
                } else {
                    // Coalesce typing before enumerating a live directory.
                    if debounce {
                        try await Task.sleep(nanoseconds: 150_000_000)
                        guard directoryRequest == request else { return }
                    }
                    listing = .live(try await client.get(query.endpoint))
                }
            case .scanned:
                listing = .scanned(try await client.get(query.endpoint))
            }
            try Task.checkCancellation()
            guard directoryRequest == request else { return }
            guard FilePathKey.matches(listing.path, query.path) else {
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
        await prepareFileTable(for: listing.items) { directoryRequest == request }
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
        requestedDirectory = query
        let previous = directory.latest.flatMap { query.canRetainRows(from: $0.query) || query == $0.query ? $0 : nil }
        if let previous, previous.query == query {
            if directory.response(for: query) == nil { directory = .loaded(query, previous.listing) }
        } else {
            // A filter change while opening the folder needs a fresh read.
            directory = .loading(previous: previous)
        }
    }

    func invalidateDirectory() {
        cancelDirectoryEntryRead()
        cachedFileRows = nil
        directoryRequest = UUID()
        requestedDirectory = nil
        directoryRevision &+= 1
        scannedDirectories.removeAll()
        directory = .idle
    }
}
