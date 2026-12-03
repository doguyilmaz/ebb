struct DirectoryQuery: Equatable {
    enum Source: Equatable {
        case live(filter: String, limit: Int)
        case scanned

        static func == (lhs: Self, rhs: Self) -> Bool {
            switch (lhs, rhs) {
            case (.scanned, .scanned): true
            case let (.live(a, limit), .live(b, otherLimit)): limit == otherLimit && a.utf8.elementsEqual(b.utf8)
            default: false
            }
        }
    }

    let path: String
    let scanID: String
    let revision: Int
    let client: ObjectIdentifier
    let source: Source

    var endpoint: String {
        switch source {
        case let .live(filter, limit): DiskFormat.query("/directory", ["path": path, "q": filter, "limit": String(limit)])
        case .scanned: DiskFormat.query("/children", ["path": path, "limit": "2000"])
        }
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        FilePathKey.matches(lhs.path, rhs.path) && lhs.client == rhs.client &&
            lhs.scanID == rhs.scanID && lhs.revision == rhs.revision && lhs.source == rhs.source
    }

    func isFilterEdit(after previous: Self?) -> Bool {
        guard let previous, canRetainRows(from: previous),
              case let .live(filter, limit) = source, case let .live(old, oldLimit) = previous.source else { return false }
        return !filter.isEmpty && limit == oldLimit && !filter.utf8.elementsEqual(old.utf8)
    }

    func canRetainRows(from previous: DirectoryQuery) -> Bool {
        guard case .live = source else { return false }
        return FilePathKey.matches(path, previous.path) && sharesScope(with: previous)
    }

    func sharesScope(with previous: DirectoryQuery) -> Bool {
        guard scanID == previous.scanID, revision == previous.revision, client == previous.client else { return false }
        switch (source, previous.source) {
        case (.live, .live), (.scanned, .scanned): return true
        default: return false
        }
    }
}
