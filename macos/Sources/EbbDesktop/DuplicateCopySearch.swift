import EbbCore
import Foundation

/// The ordinary list is a view onto the original copies with one keeper omitted.
final class DuplicateCopySearchRows: Sendable {
    let group: DuplicateGroup
    let keeper: Int
    let keeperName: String
    let query: String
    let matches: [Int]?

    init(group: DuplicateGroup, keeper: Int, query: String = "", matches: [Int]? = nil) {
        self.group = group
        self.keeper = keeper
        keeperName = (group.copies[keeper].path as NSString).lastPathComponent
        self.query = query
        self.matches = matches
    }

    var count: Int { matches?.count ?? group.copies.count - 1 }

    func copy(at row: Int) -> DuplicateCopy? {
        guard (0..<count).contains(row) else { return nil }
        let offset = matches?[row] ?? (row < keeper ? row : row + 1)
        return group.copies[offset]
    }
}

actor DuplicateCopySearch {
    func rows(in source: DuplicateCopySearchRows, matching query: String) throws -> DuplicateCopySearchRows {
        guard !query.isEmpty else { return source }
        var matches: [Int] = []
        for (index, copy) in source.group.copies.enumerated() {
            if index.isMultiple(of: 128) { try Task.checkCancellation() }
            if index != source.keeper, copy.path.localizedCaseInsensitiveContains(query) { matches.append(index) }
        }
        return .init(group: source.group, keeper: source.keeper, query: query, matches: matches)
    }
}
