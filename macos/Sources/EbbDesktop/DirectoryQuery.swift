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
        guard case .live = source, case .live = previous.source else { return false }
        return path == previous.path && scanID == previous.scanID &&
            revision == previous.revision && client == previous.client
    }
}
