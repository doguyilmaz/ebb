import Combine
import EbbCore

struct DuplicateResultProjection: Sendable {
    let groups: [DuplicateGroup]
    let filterHits: [String: DuplicateFilterHit]
    let extraBytes: UInt64
    let extraCopyCount: Int
    var locationCheckGroupIDs: Set<String> = []
    var positionsByGroup: [String: Int]?

    func group(withID id: String?) -> DuplicateGroup? {
        guard let id else { return nil }
        if let positionsByGroup { return positionsByGroup[id].map { groups[$0] } }
        return groups.first { $0.id == id }
    }

    static let empty = Self(groups: [], filterHits: [:], extraBytes: 0, extraCopyCount: 0)
}

struct DuplicateProjectionDisplay {
    let projection: DuplicateResultProjection
    let updating: Bool
    let reviewRequest: DuplicateProjectionRequest?
}

/// The current search and filters own membership. Keeper changes only adjust
/// the affected groups' estimates and can therefore reuse the filtered result.
@MainActor final class DuplicateResultProjectionCache: ObservableObject {
    typealias Prepare = @Sendable (DuplicateProjectionRequest, [String: String]) async throws -> PreparedDuplicateProjection
    private var publishedRequest: DuplicateProjectionRequest?
    private var pendingGeneration = 0
    private var keeping: [String: String] = [:]
    private var matches: [DuplicateResultMatch] = []
    private var projection: DuplicateResultProjection = .empty {
        didSet { cachedReview = nil }
    }
    private var cachedReview: (draft: DuplicateReviewDraft, scope: DuplicateReviewScope)?
    private let prepare: Prepare
    private(set) var buildCount = 0
    @Published private var loadVersion = 0

    init(prepare: Prepare? = nil) {
        let worker = DuplicateProjectionWorker()
        self.prepare = prepare ?? { request, keeping in try await worker.prepare(request, keeping: keeping) }
    }

    func project(_ result: DuplicateResult, filter: DuplicateResultFilter?, keeping: [String: String]) -> DuplicateResultProjection {
        let request = DuplicateProjectionRequest(result: result, filter: filter)
        if !isCurrent(request) {
            pendingGeneration &+= 1
            install(PreparedDuplicateProjection(request, keeping: keeping, checkCancellation: {}), request: request, keeping: keeping)
        } else if self.keeping != keeping {
            adjustEstimates(keeping)
        }
        return projection
    }

    func display(_ request: DuplicateProjectionRequest?, keeping: [String: String]) -> DuplicateProjectionDisplay {
        guard let request else {
            clear()
            return .init(projection: .empty, updating: false, reviewRequest: nil)
        }
        guard request.usesBackgroundFiltering else {
            return .init(projection: project(request.result, filter: request.filter, keeping: keeping), updating: false, reviewRequest: request)
        }
        guard publishedRequest?.result == request.result else {
            return .init(projection: .empty, updating: true, reviewRequest: nil)
        }
        if self.keeping != keeping { adjustEstimates(keeping) }
        let current = isCurrent(request)
        return .init(projection: projection, updating: !current, reviewRequest: current ? request : nil)
    }

    func isCurrent(_ request: DuplicateProjectionRequest) -> Bool { publishedRequest == request }

    func display(_ request: DuplicateProjectionRequest?, draft: DuplicateReviewDraft)
        -> (matches: DuplicateProjectionDisplay, scope: DuplicateReviewScope) {
        let matches = display(request, keeping: draft.keepers)
        // A pending search can show either the previous filter or an empty workspace.
        // Only a nonempty display belongs to the installed projection.
        if !matches.projection.groups.isEmpty, let cachedReview, cachedReview.draft == draft {
            return (matches, cachedReview.scope)
        }
        let scope = DuplicateReviewScope(matches.projection, skipping: draft.skippedGroups,
                                         keeping: draft.keepers, leaving: draft.leftCopies)
        if !matches.projection.groups.isEmpty { cachedReview = (draft, scope) }
        return (matches, scope)
    }

    func load(_ request: DuplicateProjectionRequest, keeping: [String: String]) async {
        pendingGeneration &+= 1
        let generation = pendingGeneration
        guard !isCurrent(request), !Task.isCancelled,
              let prepared = try? await prepare(request, keeping),
              !Task.isCancelled, generation == pendingGeneration else { return }
        install(prepared, request: request, keeping: keeping)
        loadVersion &+= 1
    }

    private func install(_ prepared: PreparedDuplicateProjection, request: DuplicateProjectionRequest, keeping: [String: String]) {
        publishedRequest = request
        self.keeping = keeping
        matches = prepared.matches
        projection = prepared.projection
        buildCount += 1
    }

    private func adjustEstimates(_ keeping: [String: String]) {
        var previousBytes: UInt64 = 0
        var adjustedBytes: UInt64 = 0
        var changedIDs = Set(keeping.keys.filter { self.keeping[$0] != keeping[$0] })
        changedIDs.formUnion(self.keeping.keys.filter { keeping[$0] == nil })
        let affected = projection.positionsByGroup.map { positions in
            changedIDs.compactMap { positions[$0] }
        } ?? matches.indices.filter { changedIDs.contains(matches[$0].group.id) }

        var changedRows: [Int] = []
        for index in affected {
            let group = matches[index].group
            let updated = group.extraBytes(keeping: keeping[group.id])
            guard matches[index].extraBytes != updated else { continue }
            previousBytes += matches[index].extraBytes
            adjustedBytes += updated
            matches[index].extraBytes = updated
            changedRows.append(index)
        }
        self.keeping = keeping
        guard !changedRows.isEmpty else { return }
        let groups = publishedRequest?.filter?.order == .space ? rankedGroups(afterChanging: changedRows) : projection.groups
        projection = .init(groups: groups, filterHits: projection.filterHits,
            extraBytes: projection.extraBytes - previousBytes + adjustedBytes,
            extraCopyCount: projection.extraCopyCount, locationCheckGroupIDs: projection.locationCheckGroupIDs, positionsByGroup: projection.positionsByGroup)
    }

    private func rankedGroups(afterChanging changedRows: [Int]) -> [DuplicateGroup] {
        let precedes = DuplicateResultMatch.bySpace
        let orderChanged = changedRows.contains { index in
            (index > 0 && precedes(matches[index], matches[index - 1])) ||
                (index + 1 < matches.count && precedes(matches[index + 1], matches[index]))
        }
        guard orderChanged else { return projection.groups }
        guard changedRows.count == 1, let origin = changedRows.first else {
            matches.sort(by: precedes)
            refreshPositions(in: matches.indices)
            return matches.map(\.group)
        }

        // The other rows are still ordered. Locate the moved row without
        // comparing every match and update only the indices it crosses.
        let moved = matches.remove(at: origin)
        var lower = 0
        var upper = matches.count
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if precedes(matches[middle], moved) { lower = middle + 1 }
            else { upper = middle }
        }
        let destination = lower
        matches.insert(moved, at: destination)
        refreshPositions(in: min(origin, destination)..<max(origin, destination) + 1)
        var groups = projection.groups
        groups.remove(at: origin)
        groups.insert(moved.group, at: destination)
        return groups
    }

    private func refreshPositions(in range: Range<Int>) {
        guard projection.positionsByGroup != nil else { return }
        for index in range { projection.positionsByGroup?[matches[index].group.id] = index }
    }

    func needsLocationCheck(for group: DuplicateGroup) -> Bool? {
        guard let offset = projection.positionsByGroup?[group.id], projection.groups[offset] == group else { return nil }
        return projection.locationCheckGroupIDs.contains(group.id)
    }

    func position(of groupID: String, in groups: [DuplicateGroup]) -> Int? {
        if let positions = indexedPositions(in: groups) { return positions[groupID] }
        return groups.firstIndex { $0.id == groupID }
    }

    /// Repeated IDs in older results need the full outline lookup.
    func indexedPositions(in groups: [DuplicateGroup]) -> [String: Int]? {
        guard projection.groups == groups else { return nil }
        return projection.positionsByGroup
    }

    func clear() {
        pendingGeneration &+= 1
        guard publishedRequest != nil else { return }
        publishedRequest = nil; keeping.removeAll(); matches.removeAll()
        projection = .empty
    }
}
