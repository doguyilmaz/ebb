import Combine
import EbbCore

struct DuplicateResultProjection {
    let groups: [DuplicateGroup]
    let extraBytes: UInt64
    let hasExtras: Bool

    static let empty = Self(groups: [], extraBytes: 0, hasExtras: false)
}

/// The current search and filters own membership. Keeper changes only adjust
/// the affected groups' estimates and can therefore reuse the filtered result.
@MainActor final class DuplicateResultProjectionCache: ObservableObject {
    private var result: DuplicateResult?
    private var filter: DuplicateResultFilter?
    private var keeping: [String: String] = [:]
    private var matches: [DuplicateResultMatch] = []
    private var projection: DuplicateResultProjection = .empty
    private(set) var buildCount = 0

    func project(_ result: DuplicateResult, filter: DuplicateResultFilter?, keeping: [String: String]) -> DuplicateResultProjection {
        if self.result != result || self.filter != filter {
            self.result = result
            self.filter = filter
            self.keeping = keeping
            rebuild(result, filter: filter, keeping: keeping)
        } else if self.keeping != keeping {
            adjustEstimates(keeping)
        }
        return projection
    }

    private func rebuild(_ result: DuplicateResult, filter: DuplicateResultFilter?, keeping: [String: String]) {
        matches = filter?.matches(in: result, keeping: keeping) ?? result.groups.enumerated().map { offset, group in
            DuplicateResultMatch(offset: offset, group: group, extraBytes: group.extraBytes(keeping: keeping[group.id]))
        }
        let groups = matches.map(\.group)
        let hasExtras = groups.contains { group in
            guard let first = group.copies.first else { return false }
            return group.copies.dropFirst().contains { $0.path != first.path }
        }
        projection = .init(groups: groups, extraBytes: matches.reduce(0) { $0 + $1.extraBytes }, hasExtras: hasExtras)
        buildCount += 1
    }

    private func adjustEstimates(_ keeping: [String: String]) {
        var previousBytes: UInt64 = 0
        var adjustedBytes: UInt64 = 0
        var estimateChanged = false
        var changedIDs = Set(keeping.keys.filter { self.keeping[$0] != keeping[$0] })
        changedIDs.formUnion(self.keeping.keys.filter { keeping[$0] == nil })

        for index in matches.indices {
            let group = matches[index].group
            guard changedIDs.contains(group.id) else { continue }
            let updated = group.extraBytes(keeping: keeping[group.id])
            guard matches[index].extraBytes != updated else { continue }
            previousBytes += matches[index].extraBytes
            adjustedBytes += updated
            matches[index].extraBytes = updated
            estimateChanged = true
        }
        self.keeping = keeping
        guard estimateChanged else { return }
        let groups: [DuplicateGroup]
        if filter?.order == .space {
            // Start with the current order so a single changed weight makes
            // only a small change. Ties still follow the original result.
            matches.sort(by: DuplicateResultMatch.bySpace)
            groups = matches.map(\.group)
        } else {
            groups = projection.groups
        }
        projection = .init(groups: groups, extraBytes: projection.extraBytes - previousBytes + adjustedBytes,
            hasExtras: projection.hasExtras)
    }

    func clear() {
        guard result != nil else { return }
        result = nil; filter = nil; keeping.removeAll(); matches.removeAll()
        projection = .empty
    }
}
