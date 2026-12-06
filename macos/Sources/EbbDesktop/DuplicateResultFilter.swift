import EbbCore
import Foundation

struct DuplicateResultMatch: Sendable {
    let offset: Int
    let group: DuplicateGroup
    let filterHit: DuplicateFilterHit?
    var extraBytes: UInt64

    static func bySpace(_ lhs: Self, _ rhs: Self) -> Bool {
        lhs.extraBytes == rhs.extraBytes ? lhs.offset < rhs.offset : lhs.extraBytes > rhs.extraBytes
    }
}

struct DuplicateResultFilter: Equatable, Sendable {
    let query: String
    let category: DuplicateFileCategory
    let order: DuplicateMatchOrder

    var isActive: Bool { !query.isEmpty || category != .all }
    func matches(in result: DuplicateResult, keeping choices: [String: String],
                 checkCancellation: () throws -> Void) rethrows -> [DuplicateResultMatch] {
        let candidates = try result.groups.enumerated().compactMap { offset, group -> (match: DuplicateResultMatch, name: String)? in
            if offset.isMultiple(of: 128) { try checkCancellation() }
            guard category.includes(group) else { return nil }
            let hit: DuplicateFilterHit?
            if query.isEmpty {
                hit = nil
            } else {
                hit = try filterHit(in: group, checkCancellation: checkCancellation)
                guard hit != nil else { return nil }
            }
            let match = DuplicateResultMatch(offset: offset, group: group, filterHit: hit,
                extraBytes: group.extraBytes(keeping: choices[group.id]))
            let path = hit?.first ?? group.copies.first?.path ?? ""
            let name = order == .name ? (path as NSString).lastPathComponent : ""
            return (match: match, name: name)
        }
        var comparisons = 0
        return try candidates.sorted { lhs, rhs in
            comparisons += 1
            if comparisons.isMultiple(of: 128) { try checkCancellation() }
            switch order {
            case .space:
                return DuplicateResultMatch.bySpace(lhs.match, rhs.match)
            case .name:
                let comparison = lhs.name.localizedStandardCompare(rhs.name)
                if comparison != .orderedSame { return comparison == .orderedAscending }
            case .copies:
                let first = lhs.match.group.copies.count, second = rhs.match.group.copies.count
                if first != second { return first > second }
            }
            return lhs.match.offset < rhs.match.offset
        }.map(\.match)
    }

    private func filterHit(in group: DuplicateGroup, checkCancellation: () throws -> Void) rethrows -> DuplicateFilterHit? {
        // One copy can be kept. Two distinct hits suffice to choose a valid
        // comparison after any keeper change without running the filter again.
        var first: String?
        for (index, copy) in group.copies.enumerated() {
            if index.isMultiple(of: 128) { try checkCancellation() }
            guard copy.path != first, copy.path.localizedCaseInsensitiveContains(query) else { continue }
            if let first { return DuplicateFilterHit(first: first, second: copy.path) }
            first = copy.path
        }
        return first.map { DuplicateFilterHit(first: $0, second: nil) }
    }
}
