import EbbCore
import Foundation

struct DuplicateResultMatch: Sendable {
    let offset: Int
    let group: DuplicateGroup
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
        let candidates = try result.groups.enumerated().filter { offset, group in
            if offset.isMultiple(of: 128) { try checkCancellation() }
            return category.includes(group) && (query.isEmpty || group.copies.contains { $0.path.localizedCaseInsensitiveContains(query) })
        }.map { offset, group in
            let match = DuplicateResultMatch(offset: offset, group: group, extraBytes: group.extraBytes(keeping: choices[group.id]))
            let name = order == .name ? ((group.copies.first?.path ?? "") as NSString).lastPathComponent : ""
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
}
