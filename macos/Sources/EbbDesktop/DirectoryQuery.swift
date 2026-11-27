struct DirectoryQuery: Equatable {
    enum Source: Equatable {
        case live(filter: String, limit: Int)
        case scanned
    }

    let path: String
    let scanID: String
    let revision: Int
    let client: ObjectIdentifier
    let source: Source

    func canRetainRows(from previous: DirectoryQuery) -> Bool {
        guard case .live = source else { return false }
        return path == previous.path && sharesScope(with: previous)
    }

    func sharesScope(with previous: DirectoryQuery) -> Bool {
        guard scanID == previous.scanID, revision == previous.revision, client == previous.client else { return false }
        switch (source, previous.source) {
        case (.live, .live), (.scanned, .scanned): return true
        default: return false
        }
    }
}
