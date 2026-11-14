import EbbCore
import Foundation
import XCTest
@testable import EbbDesktop

@MainActor
final class VerifiedDuplicatePlanTests: XCTestCase {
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
