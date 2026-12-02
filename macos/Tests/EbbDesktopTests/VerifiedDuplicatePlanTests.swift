import EbbCore
import Foundation
import XCTest
@testable import EbbDesktop

@MainActor
final class VerifiedDuplicatePlanTests: XCTestCase {
    func testReviewRejectsIndistinguishablePathsOnlyInSelectedMatches() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.setCapabilities(["verified-duplicate-removal-v1", "duplicate-copy-selection-v1"])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DesktopURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let store = EbbStore()
        store.connection = .ready(try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47340/api/v1")),
                                                 token: "fixture", session: session))
        let name = "/scan/Caf\u{00e9}.pdf"
        let otherSpelling = "/scan/Cafe\u{0301}.pdf"
        let collision = DuplicateGroup(size: 10, copies: [.init(path: name), .init(path: otherSpelling), .init(path: "/scan/third")])
        let separate = DuplicateGroup(size: 20, copies: [.init(path: "/scan/original"), .init(path: "/scan/backup")])
        let result = DuplicateResult(root: "/scan", time: "saved", groups: [collision, separate], verification: "stable-files-v1")
        XCTAssertNil(DuplicateReviewExpectation(result: result, selection: result.removalSelection(including: [collision.id]),
                                                 groups: [collision.id]))
        store.duplicates = .init(result: result)
        await store.reviewDuplicateMatches(result, groups: [collision.id, separate.id], draft: store.duplicateChoices.reviewDraft)
        let requests = await DesktopTransport.shared.count("plans")
        XCTAssertEqual(requests, 0)
        XCTAssertNil(store.reviewPlan)
        XCTAssertTrue(store.error?.contains("Finder") == true)
        XCTAssertNotNil(DuplicateReviewExpectation(result: result, selection: result.removalSelection(including: [separate.id]),
                                                    groups: [separate.id]))
        let otherGroup = DuplicateGroup(size: 20, copies: [.init(path: otherSpelling), .init(path: "/scan/elsewhere")])
        let collidingRows = DuplicateResult(root: "/scan", time: "saved", groups: [
            .init(size: 10, copies: [.init(path: name), .init(path: "/scan/one")]), otherGroup
        ])
        XCTAssertNil(DuplicateReviewExpectation(result: collidingRows, selection: collidingRows.removalSelection(),
                                                 groups: [name]))
        await store.stop()
    }

    func testReviewChecksTheActionAndEveryCopyThatStays() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.setCapabilities(["verified-duplicate-removal-v1", "duplicate-copy-selection-v1"])
        addTeardownBlock { await DesktopTransport.shared.setPlanResponse(nil) }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DesktopURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let store = EbbStore()
        store.connection = .ready(try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47340/api/v1")),
                                                 token: "fixture", session: session))
        addTeardownBlock { await store.stop() }
        let keeper = "/scan/Originals/Montréal.mov"
        let archive = "/scan/Archive/Montréal.mov"
        let extra = "/scan/Inbox/Montréal.mov"
        let group = DuplicateGroup(size: 2_000_000, copies: [.init(path: keeper), .init(path: archive), .init(path: extra)])
        let result = DuplicateResult(root: "/scan", time: "shown", groups: [group], verification: "stable-files-v1")
        store.duplicates = .init(result: result)
        let choices = store.duplicateChoices
        choices.keep(keeper, in: group)
        choices.includeCopy(false, path: archive, in: group, revision: choices.resultRevision)
        func item(_ action: String, path: String? = nil) -> PlanItem {
            .init(path: path ?? extra, safety: "caution", action: .init(kind: action), duplicateKeeperPath: keeper)
        }
        func reply(items: [PlanItem], keeps: [String], approved: Bool = false) -> Plan {
            .init(id: "review-plan", created: "", expires: "2100-01-01T00:00:00Z", source: "ui", items: items,
                  needsApproval: true, approved: approved, duplicateKeepPaths: keeps)
        }
        let wrong: [(String, Plan)] = [
            ("permanent deletion", reply(items: [item("delete")], keeps: [keeper, archive])),
            ("missing unchecked copy", reply(items: [item("trash")], keeps: [keeper])),
            ("unrelated retained file", reply(items: [item("trash")], keeps: [keeper, "/scan/Other/Montréal.mov"])),
            ("earlier approval", reply(items: [item("trash")], keeps: [keeper, archive], approved: true)),
            ("different path bytes", reply(items: [item("trash", path: extra.decomposedStringWithCanonicalMapping)], keeps: [keeper, archive]))
        ]
        for (index, mismatch) in wrong.enumerated() {
            await DesktopTransport.shared.setPlanResponse(mismatch.1)
            await store.reviewDuplicateMatches(result, groups: [group.id], draft: choices.reviewDraft)
            XCTAssertNil(store.reviewPlan, mismatch.0)
            XCTAssertTrue(store.reviews.isEmpty, mismatch.0)
            let discards = await DesktopTransport.shared.count("discard")
            XCTAssertEqual(discards, index + 1, mismatch.0)
            store.reviewPlan = nil
            store.reviews = []
        }

        choices.includeCopy(true, path: archive, in: group, revision: choices.resultRevision)
        await DesktopTransport.shared.setPlanResponse(reply(items: [item("trash", path: archive)], keeps: [keeper]))
        await store.reviewDuplicateMatches(result, groups: [group.id], draft: choices.reviewDraft)
        XCTAssertNil(store.reviewPlan, "The full-match request expects both extra copies")
        XCTAssertTrue(store.reviews.isEmpty)
        let discards = await DesktopTransport.shared.count("discard")
        XCTAssertEqual(discards, wrong.count + 1)

        await DesktopTransport.shared.setPlanResponse(reply(items: [item("trash", path: archive), item("trash")], keeps: [keeper]))
        await store.reviewDuplicateMatches(result, groups: [group.id], draft: choices.reviewDraft)
        XCTAssertEqual(store.reviewPlan?.items.map(\.path), [archive, extra])
        XCTAssertEqual(store.reviewPlan?.duplicateKeepPaths, [keeper])
    }

    func testAnUnrelatedKeeperInTheReturnedReviewRetiresThatReview() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.setCapabilities(["verified-duplicate-removal-v1", "duplicate-copy-selection-v1"])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DesktopURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let client = try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47340/api/v1")),
                                   token: "fixture", session: session)
        let store = EbbStore()
        store.connection = .ready(client)
        let kept = "/scan/Originals/Harbor.pdf", unchecked = "/scan/Archive/Harbor.pdf", extra = "/scan/Inbox/Harbor.pdf"
        let group = DuplicateGroup(size: 2_000_000, copies: [.init(path: kept), .init(path: unchecked), .init(path: extra)])
        let result = DuplicateResult(root: "/scan", time: "shown", groups: [group], verification: "stable-files-v1")
        store.duplicates = .init(result: result)
        let choices = store.duplicateChoices
        choices.keep(kept, in: group)
        choices.includeCopy(false, path: unchecked, in: group, revision: choices.resultRevision)
        let wrongPair = PlanItem(path: extra, safety: "caution", action: .init(kind: "trash"), duplicateKeeperPath: unchecked)
        await DesktopTransport.shared.setPlanResponse(Plan(id: "review-plan", created: "", expires: "2100-01-01T00:00:00Z",
            source: "ui", items: [wrongPair], needsApproval: true, duplicateKeepPaths: [kept, unchecked]))
        await store.reviewDuplicateMatches(result, groups: [group.id], draft: choices.reviewDraft)
        await DesktopTransport.shared.setPlanResponse(nil)
        XCTAssertNil(store.reviewPlan)
        XCTAssertTrue(store.error?.contains("didn’t match the selected copies") == true)
        let discardCount = await DesktopTransport.shared.count("discard")
        XCTAssertEqual(discardCount, 1)
        await store.stop()
    }

    func testChangedPreviewBlocksPreparedPlanBeforeApprovalOrExecution() async throws {
        for duringApproval in [false, true] {
            await DesktopTransport.shared.reset()
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [DesktopURLProtocol.self]
            let client = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47340/api/v1")!,
                                       token: "fixture", session: URLSession(configuration: configuration))
            let store = EbbStore()
            store.connection = .ready(client)
            let group = DuplicateGroup(size: 2_000_000, copies: [.init(path: "/scan/original.pdf"), .init(path: "/scan/copy.pdf")])
            let choices = store.duplicateChoices
            store.duplicates = .init(result: .init(root: "/scan", time: "shown", groups: [group], verification: "stable-files-v1"))
            let plan = Plan(id: "review-plan", created: "", expires: Date().addingTimeInterval(600).ISO8601Format(),
                            source: "ui", items: [.init(path: "/scan/copy.pdf", safety: "caution", action: .init(kind: "trash"))],
                            needsApproval: true, duplicateKeepPaths: ["/scan/original.pdf"])
            if duringApproval { await DesktopTransport.shared.holdOverviewRead("approve") }
            else { choices.markPreviewChanged(in: group, revision: choices.resultRevision) }

            let task = Task { try await store.execute(plan, approveOnly: false) }
            if duringApproval {
                await DesktopTransport.shared.waitUntilHeld()
                choices.markPreviewChanged(in: group, revision: choices.resultRevision)
                await DesktopTransport.shared.release()
            }
            do { _ = try await task.value; XCTFail("The outdated review executed") }
            catch PlanReviewError.duplicatePreviewChanged {}
            let approvals = await DesktopTransport.shared.count("approve")
            let executions = await DesktopTransport.shared.count("execute")
            XCTAssertEqual(approvals, duringApproval ? 1 : 0)
            XCTAssertEqual(executions, 0)
            XCTAssertFalse(store.cleaning)
            await store.stop()
        }
    }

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
            let task = Task { await store.reviewDuplicateMatches(original, groups: [group.id], draft: store.duplicateChoices.reviewDraft) }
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

    func testReviewRejectsAStaleKeeperAndARetiredDisplayedResult() async throws {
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
        await store.reviewDuplicateMatches(earlier, groups: [group.id], draft: store.duplicateChoices.reviewDraft)
        await store.reviewDuplicateMatches(shown, groups: [], draft: store.duplicateChoices.reviewDraft)
        let rejectedCount = await DesktopTransport.shared.count("plans")
        XCTAssertEqual(rejectedCount, 0)

        store.duplicateChoices.keep("/scan/copy", in: group)
        let clickedDraft = store.duplicateChoices.reviewDraft
        store.duplicateChoices.keep("/scan/original", in: group)
        await store.reviewDuplicateMatches(shown, groups: [group.id], draft: clickedDraft)
        let staleDraftRequests = await DesktopTransport.shared.count("plans")
        XCTAssertEqual(staleDraftRequests, 0)
        await store.reviewDuplicateMatches(shown, groups: [group.id], draft: store.duplicateChoices.reviewDraft)
        let request = await DesktopTransport.shared.lastPlanRequest()
        XCTAssertEqual(request?.duplicates?.keepPaths, ["/scan/original"])
        XCTAssertEqual(request?.duplicates?.resultTime, shown.time)
        await store.stop()
    }

    func testChangingTheFilterOrReincludingACopyRetiresThePendingReview() async throws {
        for endpoint in ["health", "plans"] {
            await DesktopTransport.shared.reset()
            await DesktopTransport.shared.setCapabilities(["verified-duplicate-removal-v1", "duplicate-copy-selection-v1"])
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [DesktopURLProtocol.self]
            let client = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47340/api/v1")!, token: "fixture",
                                       session: URLSession(configuration: configuration))
            let store = EbbStore()
            store.connection = .ready(client)
            let keeper = "/scan/Original/Harbor.dat", archive = "/scan/Archive/Harbor.dat", target = "/scan/Delivery/Harbor.dat"
            let group = DuplicateGroup(size: 2_000_000, copies: [.init(path: keeper), .init(path: archive), .init(path: target)])
            let result = DuplicateResult(root: "/scan", time: "shown", groups: [group], verification: "stable-files-v1")
            store.duplicates = .init(result: result)
            let choices = store.duplicateChoices
            choices.keep(keeper, in: group)
            choices.includeCopy(false, path: archive, in: group, revision: choices.resultRevision)
            let draft = choices.reviewDraft
            await DesktopTransport.shared.holdOverviewRead(endpoint)
            let task = Task { await store.reviewDuplicateMatches(result, groups: [group.id], draft: draft) }
            await DesktopTransport.shared.waitUntilHeld()
            if endpoint == "health" { choices.filter = "Delivery" }
            else { choices.includeCopy(true, path: archive, in: group, revision: choices.resultRevision) }
            await DesktopTransport.shared.release()
            await task.value
            let requests = await DesktopTransport.shared.count("plans")
            let discarded = await DesktopTransport.shared.count("discard")
            XCTAssertEqual(requests, endpoint == "health" ? 0 : 1)
            XCTAssertEqual(discarded, endpoint == "health" ? 0 : 1)
            if endpoint == "plans" {
                let sent = await DesktopTransport.shared.lastPlanRequest()
                XCTAssertEqual(sent?.duplicates?.copyGroups, [.init(keepPath: keeper, targetPaths: [target])])
            }
            XCTAssertNil(store.reviewPlan)
            XCTAssertTrue(store.reviews.isEmpty)
            await store.stop()
        }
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
        await store.reviewDuplicateMatches(result, groups: [north.id], draft: choices.reviewDraft)
        let sentBefore = await DesktopTransport.shared.count("plans")
        XCTAssertEqual(sentBefore, 0)

        let keeper = south.copies[1].path
        choices.keep(keeper, in: south)
        await store.reviewDuplicateMatches(result, groups: [north.id, south.id], draft: choices.reviewDraft)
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
