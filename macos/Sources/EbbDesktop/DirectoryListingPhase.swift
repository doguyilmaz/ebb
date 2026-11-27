enum DirectoryListingPhase {
    case idle
    case loading(previous: (query: DirectoryQuery, listing: DirectoryListing)?)
    case loaded(DirectoryQuery, DirectoryListing)
    case failed(DirectoryQuery, String, previous: (query: DirectoryQuery, listing: DirectoryListing)?)
    case sourceChanged(DirectoryQuery)

    var response: DirectoryListing? {
        if case .loaded(_, let response) = self { return response }
        return nil
    }

    func response(for query: DirectoryQuery?) -> DirectoryListing? {
        if case .loaded(let current, let response) = self, current == query { return response }
        return nil
    }

    var latest: (query: DirectoryQuery, listing: DirectoryListing)? {
        switch self {
        case .loaded(let query, let listing): (query, listing)
        case .loading(let previous), .failed(_, _, let previous): previous
        default: nil
        }
    }

    func hasRetainedRows(for query: DirectoryQuery?) -> Bool {
        guard let query, let latest, !latest.listing.items.isEmpty else { return false }
        return query.canRetainRows(from: latest.query)
    }

    var isLoading: Bool { if case .loading = self { true } else { false } }

    func error(for query: DirectoryQuery?) -> String? {
        if case .failed(let current, let message, _) = self, current == query { return message }
        if sourceChanged(for: query) { return "The scan location changed. Choose it again to read its files." }
        return nil
    }

    func sourceChanged(for query: DirectoryQuery?) -> Bool {
        if case .sourceChanged(let current) = self, current == query { return true }
        return false
    }
}
