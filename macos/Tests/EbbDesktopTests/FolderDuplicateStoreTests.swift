import AppKit
import Combine
import EbbCore
import Foundation
import XCTest
@testable import EbbDesktop

@MainActor
final class FolderDuplicateStoreTests: XCTestCase {
    private let capabilities = ["independent-folder-duplicates-v1", "independent-folder-duplicate-removal-v1"]

    func testAnUnmountKeepsFolderMatchesAndRevokesTheSearchAndReview() async throws {
        let store = try await makeStore()
        addTeardownBlock { await store.stop() }
        let notifications = NotificationCenter()
        store.observeStorageVolumes(notifications)
        let mount = "/Volumes/Working Disk"
        store.duplicateChoices.independentFolder = mount + "/Media"
        let ready = try await search(store)
        let group = try XCTUnwrap(ready.result.groups.first)
        let keeper = try XCTUnwrap(group.copies.last?.path)
        store.duplicateChoices.keep(keeper, in: group)
        let command = try XCTUnwrap(store.duplicateSearchActions(minimum: 10).primary)

        await notify(NSWorkspace.didUnmountNotification, mount: "/Volumes/Working", on: notifications)
        XCTAssertEqual(store.folderDuplicateSearch.phase.ready?.id, ready.id)
        await notify(NSWorkspace.didUnmountNotification, mount: mount, on: notifications)
        XCTAssertNil(store.folderDuplicateSearch.phase.ready)
        XCTAssertEqual(store.displayedDuplicates?.result, ready.result)
        XCTAssertEqual(store.duplicateChoices.kept[group.id], keeper)
        XCTAssertNil(store.duplicateSearchActions(minimum: 10).primary)

        await notify(NSWorkspace.didMountNotification, mount: mount, on: notifications)
        XCTAssertNil(store.duplicateSearchActions(minimum: 10).primary)
        await store.runDuplicateSearch(command)
        await store.findDuplicates(minSize: 1 << 20)
        await store.reviewDuplicateMatches(ready.result, groups: [group.id], draft: store.duplicateChoices.reviewDraft)
        let searches = await DesktopTransport.shared.count("folders")
        let plans = await DesktopTransport.shared.count("plans")
        XCTAssertEqual(searches, 1)
        XCTAssertEqual(plans, 0)

        await store.folderDuplicateSearch.stop()
        store.duplicateChoices.chooseIndependentFolder(ready.result.root)
        XCTAssertNotNil(store.duplicateSearchActions(minimum: 10).primary)
        await store.runDuplicateSearch(command)
        let stillOneSearch = await DesktopTransport.shared.count("folders")
        XCTAssertEqual(stillOneSearch, 1, "A captured command cannot restart after reselection at the same path")
        let fresh = try await search(store)
        XCTAssertNotEqual(fresh.id, ready.id)
        XCTAssertTrue(store.duplicateChoices.kept.isEmpty)
    }

    func testAnOpenFolderReviewStopsBeforeSendingApprovalOnUnmount() async throws {
        let store = try await makeStore()
        addTeardownBlock { await store.stop() }
        let notifications = NotificationCenter()
        store.observeStorageVolumes(notifications)
        let mount = "/Volumes/Working Disk"
        let folder = mount + "/Media"
        let expiry = Date.ISO8601FormatStyle().format(Date().addingTimeInterval(900))
        let plan = Plan(id: "open-folder-review", created: "", expires: expiry, source: "ui", folderLocation: folder)
        store.reviewPlan = plan
        XCTAssertNil(store.reviewLocationIssue(for: plan, observedIssue: nil))
        await notify(NSWorkspace.didUnmountNotification, mount: mount, on: notifications)
        XCTAssertEqual(store.reviewLocationIssue(for: plan, observedIssue: nil), .searchFolderUnmounted(folder))
        do {
            _ = try await store.execute(plan, approveOnly: false)
            XCTFail("The detached folder review must not ask for approval")
        } catch PlanReviewError.location(let issue) {
            XCTAssertEqual(issue, .searchFolderUnmounted(folder))
        }
        let approvals = await DesktopTransport.shared.count("approve")
        let executions = await DesktopTransport.shared.count("execute")
        XCTAssertEqual(approvals, 0)
        XCTAssertEqual(executions, 0)
    }

    func testAReviewArrivingAfterFolderUnmountIsDiscarded() async throws {
        let store = try await makeStore()
        addTeardownBlock { await store.stop() }
        let notifications = NotificationCenter()
        store.observeStorageVolumes(notifications)
        let mount = "/Volumes/Working Disk"
        store.duplicateChoices.independentFolder = mount + "/Media"
        let ready = try await search(store)
        await DesktopTransport.shared.holdPlan()
        let review = Task { await store.reviewDuplicateMatches(ready.result, groups: Set(ready.result.groups.map(\.id)), draft: store.duplicateChoices.reviewDraft) }
        await DesktopTransport.shared.waitUntilHeld()
        await notify(NSWorkspace.didUnmountNotification, mount: mount, on: notifications)
        await DesktopTransport.shared.release()
        await review.value
        XCTAssertNil(store.reviewPlan)
        let discarded = await DesktopTransport.shared.count("discard")
        XCTAssertEqual(discarded, 1)
    }

    private func notify(_ name: Notification.Name, mount: String, on center: NotificationCenter) async {
        center.post(name: name, object: nil, userInfo: [NSWorkspace.volumeURLUserInfoKey: URL(fileURLWithPath: mount)])
        await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
    }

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
        let extras = group.copies.filter { $0.path != keeper }.map {
            PlanItem(path: $0.path, safety: "caution", action: .init(kind: "trash"))
        }
        // The older folder helper supplies targets but no retained-path metadata.
        await DesktopTransport.shared.setPlanResponse(Plan(id: "review-plan", created: "", expires: "2100-01-01T00:00:00Z",
            source: "ui", items: extras, needsApproval: true))
        addTeardownBlock { await DesktopTransport.shared.setPlanResponse(nil) }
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

    func testRefusedExecutionRetiresTheOwningSearchAndKeepsItsComparison() async throws {
        let store = try await makeStore(), ready = try await search(store)
        addTeardownBlock { await store.stop() }
        let plan = try await prepareFolderReview(ready, store: store)
        await DesktopTransport.shared.rejectExecution(status: 409, code: "folder-duplicates-changed")
        await executeRejectedReview(plan, store: store, code: "folder-duplicates-changed")

        XCTAssertNil(store.folderDuplicateSearch.phase.ready)
        XCTAssertEqual(store.displayedDuplicates?.result, ready.result)
        XCTAssertNotNil(store.duplicateSearchActions(minimum: 10).repeatLast)
        await store.reviewDuplicateMatches(ready.result, groups: Set(ready.result.groups.map(\.id)), draft: store.duplicateChoices.reviewDraft)
        let preparations = await DesktopTransport.shared.count("plans")
        XCTAssertEqual(preparations, 1, "The rejected proof must not prepare another review")
        do {
            _ = try await store.execute(plan, approveOnly: false)
            XCTFail("The retired review was retried")
        } catch PlanReviewError.unavailable { }
        let approvals = await DesktopTransport.shared.count("approve")
        XCTAssertEqual(approvals, 1, "The refused plan must not be approved again")
    }

    func testRefusalFromAnOlderReviewDoesNotRetireTheNewSearchInTheSameFolder() async throws {
        let store = try await makeStore(), older = try await search(store)
        addTeardownBlock { await store.stop() }
        let plan = try await prepareFolderReview(older, store: store)
        store.reviewPlan = nil
        let fresh = try await search(store)
        XCTAssertNotEqual(older.id, fresh.id)
        await DesktopTransport.shared.rejectExecution(status: 410, code: "folder-search-expired")
        await executeRejectedReview(plan, store: store, code: "folder-search-expired")
        XCTAssertEqual(store.folderDuplicateSearch.phase.ready?.id, fresh.id)
    }

    private func prepareFolderReview(_ ready: FolderDuplicateReady, store: EbbStore) async throws -> Plan {
        let group = try XCTUnwrap(ready.result.groups.first)
        let keeper = try XCTUnwrap(group.copyToKeep())
        let items = group.copies.filter { $0.path != keeper.path }.map {
            PlanItem(path: $0.path, safety: "caution", action: .init(kind: "trash"))
        }
        await DesktopTransport.shared.setPlanResponse(Plan(id: "review-plan", created: "", expires: "2100-01-01T00:00:00Z",
            source: "ui", items: items, needsApproval: true, duplicateKeepPaths: [keeper.path], folderLocation: ready.result.root))
        await store.reviewDuplicateMatches(ready.result, groups: [group.id], draft: store.duplicateChoices.reviewDraft)
        return try XCTUnwrap(store.reviewPlan)
    }

    private func executeRejectedReview(_ plan: Plan, store: EbbStore, code: String) async {
        do {
            _ = try await store.execute(plan, approveOnly: false)
            XCTFail("Executed an invalidated folder review")
        } catch EbbClientError.http(_, _, let received) { XCTAssertEqual(received, code) }
        catch { XCTFail("Unexpected error: \(error)") }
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
