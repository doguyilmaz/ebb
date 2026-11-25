import EbbCore
import XCTest
@testable import EbbDesktop

@MainActor
final class DuplicateBackgroundFilterTests: XCTestCase {
    private func result(time: String = "first") -> DuplicateResult {
        let groups = (0..<140).map { index in
            DuplicateGroup(size: 20, copies: [
                .init(path: "/scan/Originals/Project \(index).txt", bytes: 20),
                .init(path: "/scan/Archive/Project \(index).txt", bytes: 5)
            ])
        }
        return .init(root: "/scan", time: time, groups: groups)
    }

    private func request(_ result: DuplicateResult, query: String) -> DuplicateProjectionRequest {
        .init(result: result, filter: .init(query: query, category: .all, order: .name))
    }

    func testPendingScopeKeepsRowsVisibleAndUsesTheLatestKeeperOnCompletion() async throws {
        let gate = DuplicateFilterGate()
        let cache = DuplicateResultProjectionCache(prepare: gate.prepare)
        let result = result(), original = request(result, query: ""), filtered = request(result, query: "Archive/Project 17.txt")
        let baseline = Task { await cache.load(original, keeping: [:]) }
        await gate.wait(for: "")
        let opening = cache.display(original, keeping: [:])
        XCTAssertTrue(opening.updating)
        XCTAssertTrue(opening.projection.groups.isEmpty)
        await gate.release("")
        await baseline.value

        let work = Task { await cache.load(filtered, keeping: [:]) }
        await gate.wait(for: "Archive/Project 17.txt")
        let pending = cache.display(filtered, keeping: [:])
        XCTAssertTrue(pending.updating)
        XCTAssertEqual(pending.projection.groups.count, 140)
        XCTAssertTrue(pending.projection.filterHits.isEmpty)
        XCTAssertNil(pending.reviewRequest)
        XCTAssertFalse(cache.isCurrent(filtered), "An uncommitted filter cannot authorize a review")
        let replacement = cache.display(request(self.result(time: "replacement"), query: ""), keeping: [:])
        XCTAssertTrue(replacement.updating)
        XCTAssertTrue(replacement.projection.groups.isEmpty, "Rows from another search cannot act on the new search")

        let group = result.groups[17], keeper = group.copies[1].path
        _ = cache.display(filtered, keeping: [group.id: keeper])
        await gate.release("Archive/Project 17.txt")
        await work.value
        let ready = cache.display(filtered, keeping: [group.id: keeper])
        XCTAssertFalse(ready.updating)
        XCTAssertEqual(ready.reviewRequest, filtered)
        XCTAssertNil(pending.reviewRequest, "A previously drawn pending view cannot authorize a review later")
        XCTAssertTrue(cache.isCurrent(filtered))
        XCTAssertEqual(ready.projection.groups, [group])
        XCTAssertEqual(ready.projection.filterHits, [group.id: DuplicateFilterHit(first: keeper, second: nil)])
        XCTAssertEqual(ready.projection.extraBytes, 20)
        let selection = result.removalSelection(keeping: [group.id: keeper], including: Set(ready.projection.groups.map(\.id)))
        XCTAssertEqual(selection.keepPaths, [keeper])
    }

    func testSupersededAndCancelledWorkCannotReplaceTheNewerProjection() async {
        let gate = DuplicateFilterGate()
        let cache = DuplicateResultProjectionCache(prepare: gate.prepare)
        let result = result(), first = request(result, query: "Project 1.txt"), latest = request(result, query: "Project 42.txt")
        let old = Task { await cache.load(first, keeping: [:]) }
        await gate.wait(for: "Project 1.txt")
        let newer = Task { await cache.load(latest, keeping: [:]) }
        await gate.wait(for: "Project 42.txt")
        await gate.release("Project 42.txt")
        await newer.value
        await gate.release("Project 1.txt")
        await old.value
        XCTAssertTrue(cache.isCurrent(latest))
        XCTAssertFalse(cache.isCurrent(first))
        XCTAssertEqual(cache.display(latest, keeping: [:]).projection.groups, [result.groups[42]])

        let cancelled = Task { await cache.load(first, keeping: [:]) }
        await gate.wait(for: "Project 1.txt")
        cancelled.cancel()
        await gate.release("Project 1.txt")
        await cancelled.value
        XCTAssertTrue(cache.isCurrent(latest))
        XCTAssertFalse(cache.isCurrent(first))
    }

    func testCopyCountAlsoMovesWorkOffTheMainActorAndFilteringCooperatesWithCancellation() {
        let group = DuplicateGroup(size: 20, copies: (0..<600).map { .init(path: "/scan/Copy \($0)", bytes: 20) })
        XCTAssertTrue(request(.init(root: "/scan", time: "many copies", groups: [group]), query: "").usesBackgroundFiltering)
        XCTAssertFalse(request(.init(root: "/scan", time: "small", groups: [.init(size: 1, copies: [])]), query: "").usesBackgroundFiltering)
        var checks = 0
        XCTAssertThrowsError(try PreparedDuplicateProjection(request(result(), query: "Project"), keeping: [:]) {
            checks += 1
            if checks == 3 { throw CancellationError() }
        }) { XCTAssertTrue($0 is CancellationError) }
        checks = 0
        let large = DuplicateResult(root: "/scan", time: "many copies", groups: [group])
        XCTAssertThrowsError(try PreparedDuplicateProjection(request(large, query: "Copy 599"), keeping: [:]) {
            checks += 1
            if checks == 3 { throw CancellationError() }
        }) { XCTAssertTrue($0 is CancellationError) }
    }
}

private actor DuplicateFilterGate {
    private var held: [String: CheckedContinuation<Void, Never>] = [:]
    private var waiting: [String: CheckedContinuation<Void, Never>] = [:]

    func prepare(_ request: DuplicateProjectionRequest, _ keeping: [String: String]) async -> PreparedDuplicateProjection {
        let query = request.filter?.query ?? ""
        await withCheckedContinuation { continuation in
            held[query] = continuation
            waiting.removeValue(forKey: query)?.resume()
        }
        return PreparedDuplicateProjection(request, keeping: keeping, checkCancellation: {})
    }

    func wait(for query: String) async {
        if held[query] == nil {
            await withCheckedContinuation { waiting[query] = $0 }
        }
    }

    func release(_ query: String) { held.removeValue(forKey: query)?.resume() }
}
