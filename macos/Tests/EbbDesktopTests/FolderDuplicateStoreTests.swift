import Combine
import EbbCore
import Foundation
import XCTest
@testable import EbbDesktop

@MainActor
final class FolderDuplicateStoreTests: XCTestCase {
    private let capabilities = ["independent-folder-duplicates-v1", "independent-folder-duplicate-removal-v1"]

    func testIndependentSearchWorksWithoutAScanAndSharedEventsCannotReplaceIt() async throws {
        let store = try await makeStore()
        let ready = try await search(store)
        XCTAssertNil(store.status?.last)
        XCTAssertEqual(store.displayedDuplicates?.result, ready.result)
        let group = try XCTUnwrap(ready.result.groups.first)
        store.duplicateChoices.keep(group.copies[1].path, in: group)
        store.section = .overview
        let event = EbbEvent(name: "duplicates.progress", data: try JSONEncoder().encode(DuplicateProgress(phase: "hash", done: 1, total: 20)))
        try await store.receive(event)
        XCTAssertTrue(store.duplicates?.running == true)
        XCTAssertEqual(store.displayedDuplicates?.result, ready.result)
        try await store.receive(.init(name: "duplicates.done", data: Data()))
        XCTAssertEqual(store.duplicateChoices.kept[group.id], group.copies[1].path)
        XCTAssertEqual(store.folderDuplicateSearch.phase.ready?.id, ready.id)
        XCTAssertEqual(store.duplicateChoices.independentFolder, "/selected")
        let scans = await DesktopTransport.shared.count("scans")
        XCTAssertEqual(scans, 0)
        await store.stop()
    }

    func testReplacingAnIndependentResultClearsKeepersAfterLeavingThePage() async throws {
        let store = try await makeStore()
        let ready = try await search(store)
        let group = try XCTUnwrap(ready.result.groups.first)
        store.duplicateChoices.keep(group.copies[1].path, in: group)
        store.section = .overview
        let replacement = try await search(store)
        XCTAssertNotEqual(ready.id, replacement.id)
        XCTAssertTrue(store.duplicateChoices.kept.isEmpty)
        await store.stop()
    }

    func testReviewRoutesTheShownOwnerAndKeeperWithoutGenericTargets() async throws {
        let store = try await makeStore(), ready = try await search(store)
        let group = try XCTUnwrap(ready.result.groups.first)
        let keeper = try XCTUnwrap(group.copies.last?.path)
        store.duplicateChoices.kept[group.id] = keeper
        await store.reviewDuplicateMatches(ready.result, groups: [group.id], draft: store.duplicateChoices.reviewDraft)
        let sent = await DesktopTransport.shared.lastPlanRequest()
        let request = try XCTUnwrap(sent)
        XCTAssertEqual(request.folderSearch, ready.id)
        XCTAssertEqual(request.duplicates?.resultTime, ready.result.time)
        XCTAssertEqual(request.duplicates?.keepPaths, [keeper])
        XCTAssertTrue(request.paths.isEmpty); XCTAssertTrue(request.findingIds.isEmpty)
        XCTAssertEqual(store.reviewPlan?.id, "review-plan")
        await store.stop()
    }

    func testExpiredOrChangedOwnerCannotSendAFallbackPlan() async throws {
        let store = try await makeStore(), ready = try await search(store)
        store.folderDuplicateSearch.invalidate(id: ready.id)
        await store.reviewDuplicateMatches(ready.result, groups: Set(ready.result.groups.map(\.id)), draft: store.duplicateChoices.reviewDraft)
        await store.plan(.init(folderSearch: ready.id, source: "ui", duplicates: ready.result.removalSelection()))
        let plans = await DesktopTransport.shared.count("plans")
        XCTAssertEqual(plans, 0)
        XCTAssertNil(store.reviewPlan)
        XCTAssertEqual(store.displayedDuplicates?.result, ready.result, "Expired results remain available for comparison")
        await store.stop()
    }

    func testChangedFileResponseRevokesOnlyTheReviewedSearch() async throws {
        let store = try await makeStore(), ready = try await search(store)
        await DesktopTransport.shared.rejectStalePlan(code: "folder-duplicates-changed")
        await store.reviewDuplicateMatches(ready.result, groups: Set(ready.result.groups.map(\.id)), draft: store.duplicateChoices.reviewDraft)
        XCTAssertNil(store.folderDuplicateSearch.phase.ready)
        XCTAssertEqual(store.folderDuplicateSearch.phase.displayed?.id, ready.id)
        XCTAssertNil(store.reviewPlan); XCTAssertNil(store.error)
        await store.stop()
    }

    func testLatePlanIsDiscardedWhenItsConnectionChanges() async throws {
        let store = try await makeStore(), ready = try await search(store)
        await DesktopTransport.shared.holdPlan()
        let review = Task { await store.reviewDuplicateMatches(ready.result, groups: Set(ready.result.groups.map(\.id)), draft: store.duplicateChoices.reviewDraft) }
        await DesktopTransport.shared.waitUntilHeld()
        store.connection = .failed("Fixture connection changed")
        await DesktopTransport.shared.release(); await review.value
        XCTAssertNil(store.reviewPlan)
        let discarded = await DesktopTransport.shared.count("discard")
        XCTAssertEqual(discarded, 1, "A private review returned after navigation loses its presenter and must be retired")
        await store.stop()
    }

    private func makeStore() async throws -> EbbStore {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.setCapabilities(capabilities)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DesktopURLProtocol.self]
        let client = try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47340/api/v1")), token: "folder-store-fixture", session: URLSession(configuration: configuration))
        let store = EbbStore()
        store.connection = .ready(client); store.section = .duplicates
        store.engineCapabilities = Set(capabilities)
        store.duplicateChoices.independentFolder = "/selected"
        return store
    }

    private func search(_ store: EbbStore) async throws -> FolderDuplicateReady {
        let complete = expectation(description: "Independent search ready")
        let previousID = store.folderDuplicateSearch.phase.ready?.id
        let observer = store.folderDuplicateSearch.$phase.sink {
            if let ready = $0.ready, ready.id != previousID { complete.fulfill() }
        }
        await store.findDuplicates(minSize: 1_000_000)
        await fulfillment(of: [complete], timeout: 3)
        observer.cancel()
        return try XCTUnwrap(store.folderDuplicateSearch.phase.ready)
    }
}
