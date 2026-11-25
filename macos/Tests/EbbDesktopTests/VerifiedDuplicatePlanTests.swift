import EbbCore
import Foundation
import XCTest
@testable import EbbDesktop

@MainActor
final class VerifiedDuplicatePlanTests: XCTestCase {
    func testReplacingTheDiskSearchRetiresItsPendingDuplicateReview() async throws {
        for endpoint in ["health", "plans"] {
            await DesktopTransport.shared.reset()
            await DesktopTransport.shared.setCapabilities(["verified-duplicate-removal-v1"])
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [DesktopURLProtocol.self]
            let client = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47340/api/v1")!,
                                       token: "fixture", session: URLSession(configuration: configuration))
            let store = EbbStore()
            store.connection = .ready(client)
            let group = DuplicateGroup(size: 2_000_000, copies: [.init(path: "/scan/original"), .init(path: "/scan/copy")])
            let original = DuplicateResult(root: "/scan", time: "original", groups: [group], verification: "stable-files-v1")
            store.duplicates = .init(result: original)
            await DesktopTransport.shared.holdOverviewRead(endpoint)
            let task = Task { await store.reviewDuplicateMatches(original, groups: [group.id], keeping: [:]) }
            await DesktopTransport.shared.waitUntilHeld()
            store.duplicates = .init(result: DuplicateResult(root: "/scan", time: "replacement", groups: [group], verification: "stable-files-v1"))
            await DesktopTransport.shared.release()
            await task.value
            let sent = await DesktopTransport.shared.count("plans")
            let discarded = await DesktopTransport.shared.count("discard")
            XCTAssertEqual(sent, endpoint == "health" ? 0 : 1, endpoint)
            XCTAssertEqual(discarded, endpoint == "health" ? 0 : 1, endpoint)
            XCTAssertNil(store.reviewPlan, endpoint)
            XCTAssertTrue(store.reviews.isEmpty, endpoint)
            await store.stop()
        }
    }

    func testReviewKeepsTheClickedChoiceAndRejectsARetiredDisplayedResult() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.setCapabilities(["verified-duplicate-removal-v1"])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DesktopURLProtocol.self]
        let client = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47340/api/v1")!, token: "fixture", session: URLSession(configuration: configuration))
        let store = EbbStore()
        store.connection = .ready(client)
        let group = DuplicateGroup(size: 2_000_000, copies: [.init(path: "/scan/original"), .init(path: "/scan/copy")])
        let earlier = DuplicateResult(root: "/scan", time: "earlier", groups: [group], verification: "stable-files-v1")
        let shown = DuplicateResult(root: "/scan", time: "shown", groups: [group], verification: "stable-files-v1")
        store.duplicates = .init(result: shown)
        await store.reviewDuplicateMatches(earlier, groups: [group.id], keeping: [:])
        await store.reviewDuplicateMatches(shown, groups: [], keeping: [:])
        let rejectedCount = await DesktopTransport.shared.count("plans")
        XCTAssertEqual(rejectedCount, 0)

        let clickedKeepers = [group.id: "/scan/copy"]
        store.duplicateChoices.keep("/scan/original", in: group)
        await store.reviewDuplicateMatches(shown, groups: [group.id], keeping: clickedKeepers)
        let request = await DesktopTransport.shared.lastPlanRequest()
        XCTAssertEqual(request?.duplicates?.keepPaths, ["/scan/copy"])
        XCTAssertEqual(request?.duplicates?.resultTime, shown.time)
        await store.stop()
    }

    func testReviewExcludesSkippedMatchesEvenFromAnEarlierSelection() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.setCapabilities(["verified-duplicate-removal-v1"])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DesktopURLProtocol.self]
        let client = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47340/api/v1")!,
                                   token: "fixture", session: URLSession(configuration: configuration))
        let store = EbbStore()
        store.connection = .ready(client)
        let north = DuplicateGroup(size: 2_000_000, copies: [
            .init(path: "/scan/North/Harbor.dat"), .init(path: "/scan/Archive/Harbor.dat")
        ])
        let south = DuplicateGroup(size: 2_000_000, copies: [
            .init(path: "/scan/South/Design.dat"), .init(path: "/scan/Archive/Design.dat")
        ])
        let result = DuplicateResult(root: "/scan", time: "shown", groups: [north, south], verification: "stable-files-v1")
        store.duplicates = .init(result: result)
        let choices = store.duplicateChoices
        choices.include(false, group: north, revision: choices.resultRevision)
        await store.reviewDuplicateMatches(result, groups: [north.id], keeping: choices.kept)
        let sentBefore = await DesktopTransport.shared.count("plans")
        XCTAssertEqual(sentBefore, 0)

        let keeper = south.copies[1].path
        choices.keep(keeper, in: south)
        await store.reviewDuplicateMatches(result, groups: [north.id, south.id], keeping: choices.kept)
        let request = await DesktopTransport.shared.lastPlanRequest()
        XCTAssertEqual(request?.duplicates?.keepPaths, [keeper])
        XCTAssertTrue(request?.paths.isEmpty == true)
        await store.stop()
    }

    func testLegacyEngineCannotReceiveAFallbackPathOnlyDuplicatePlan() async throws {
        await DesktopTransport.shared.reset()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DesktopURLProtocol.self]
        let client = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47340/api/v1")!, token: "fixture", session: URLSession(configuration: configuration))
        let store = EbbStore()
        store.connection = .ready(client)
        await store.plan(PlanRequest(source: "ui", duplicates: .init(resultTime: "shown-search", keepPaths: ["/scan/keep"])))
        XCTAssertNil(store.reviewPlan)
        XCTAssertTrue(store.error?.contains("updated ebb engine") == true)
        let requests = await DesktopTransport.shared.count("plans")
        XCTAssertEqual(requests, 0)
        await store.stop()
    }

    func testSupportedEngineReceivesTheShownSearchAndKeptCopyWithoutRemovalPaths() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.setCapabilities(["verified-duplicate-removal-v1"])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DesktopURLProtocol.self]
        let client = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47340/api/v1")!, token: "fixture", session: URLSession(configuration: configuration))
        let store = EbbStore()
        store.connection = .ready(client)
        let selection = DuplicateSelection(resultTime: "2026-11-14T03:00:00Z", keepPaths: ["/scan/keep"])
        await store.plan(PlanRequest(source: "ui", duplicates: selection))
        XCTAssertEqual(store.reviewPlan?.id, "review-plan")
        let sent = await DesktopTransport.shared.lastPlanRequest()
        let request = try XCTUnwrap(sent)
        XCTAssertEqual(request.duplicates, selection)
        XCTAssertTrue(request.paths.isEmpty)
        XCTAssertTrue(store.supportsVerifiedDuplicateRemoval)
        await store.stop()
    }

    func testChangedFilesOfferInlineRecoveryOnlyForTheSearchThatWasReviewed() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.setCapabilities(["verified-duplicate-removal-v1"])
        await DesktopTransport.shared.rejectStalePlan()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DesktopURLProtocol.self]
        let client = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47340/api/v1")!, token: "fixture", session: URLSession(configuration: configuration))
        let store = EbbStore()
        store.connection = .ready(client)
        let shown = DuplicateResult(root: "/scan", time: "2026-11-14T03:00:00Z", verification: "stable-files-v1")
        await store.plan(PlanRequest(source: "ui", duplicates: .init(resultTime: shown.time, keepPaths: ["/scan/keep"])))
        XCTAssertNil(store.error)
        XCTAssertNil(store.reviewPlan)
        XCTAssertNil(store.busyAction)
        XCTAssertEqual(store.staleDuplicateResultTime, shown.time)
        let stale = DuplicateReviewReadiness(checking: false, supported: true, result: shown, staleResultTime: store.staleDuplicateResultTime)
        XCTAssertFalse(stale.canReview)
        XCTAssertTrue(stale.message.contains("Search again"))
        let refreshed = DuplicateResult(root: "/scan", time: "2026-11-14T03:01:00Z", verification: "stable-files-v1")
        XCTAssertTrue(DuplicateReviewReadiness(checking: false, supported: true, result: refreshed, staleResultTime: store.staleDuplicateResultTime).canReview)
        await store.stop()
    }
}
