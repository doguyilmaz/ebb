import Combine
import EbbCore

struct DuplicateResultProjection: Sendable {
    let groups: [DuplicateGroup]
    let filterHits: [String: DuplicateFilterHit]
    let extraBytes: UInt64
    let extraCopyCount: Int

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
    private var projection: DuplicateResultProjection = .empty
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
        if publishedRequest?.filter?.order == .space {
            // Start with the current order so a single changed weight makes
            // only a small change. Ties still follow the original result.
            matches.sort(by: DuplicateResultMatch.bySpace)
            groups = matches.map(\.group)
        } else {
            groups = projection.groups
        }
        projection = .init(groups: groups, filterHits: projection.filterHits,
            extraBytes: projection.extraBytes - previousBytes + adjustedBytes,
            extraCopyCount: projection.extraCopyCount)
    }

    func clear() {
        pendingGeneration &+= 1
        guard publishedRequest != nil else { return }
        publishedRequest = nil; keeping.removeAll(); matches.removeAll()
        projection = .empty
    }
}
