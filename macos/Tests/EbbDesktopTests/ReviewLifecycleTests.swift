import EbbCore
import Foundation
import Testing
@testable import EbbDesktop

@MainActor
struct ReviewLifecycleTests {
    private func fixture(source: String = "ui", state: String = "review", items: [PlanItem]? = nil, execution: PlanResult? = nil, issue: String? = nil, body: (EbbStore, PendingReview, String) async throws -> Void) async throws {
        let token = "review-" + UUID().uuidString
        let plan = Plan(id: "owned-review", created: "2026-11-14T03:00:00Z", expires: "2100-01-01T00:00:00.123456789Z", source: source, items: items ?? [PlanItem(path: "/scan/kept.txt", safety: "caution", action: FindingAction(kind: "trash"))], needsApproval: true, approved: state == "approved")
        let review = PendingReview(plan: plan, state: state)
        await ReviewFixtureTransport.shared.register(token, reviews: [review], execution: execution, issue: issue)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ReviewURLProtocol.self]
        let client = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47439/api/v1")!, token: token, session: URLSession(configuration: configuration))
        let store = EbbStore()
        store.connection = .ready(client)
        store.supportsReviewLifecycle = true
        do { try await body(store, review, token) }
        catch { await ReviewFixtureTransport.shared.unregister(token); throw error }
        await ReviewFixtureTransport.shared.unregister(token)
    }

    @Test func reviewLaterRemainsReachableAndDiscardKeepsSelections() async throws {
        try await fixture { store, review, token in
            store.selectedPaths = ["/scan/kept.txt"]
            store.selectedFindings = ["fixture-cache"]
            await store.refreshReviews()
            await store.openReview(review)
            #expect(store.reviewPlan?.id == review.id)
            #expect(!store.reviewOnly)
            store.reviewPlan = nil // Sheet dismissal retains the engine's review.
            await store.refreshReviews()
            #expect(store.reviews.map(\.id) == [review.id])
            await store.openReview(review)
            try await store.discardReview(review.plan)
            #expect(store.reviewPlan == nil)
            #expect(store.reviews.isEmpty)
            #expect(store.selectedPaths == ["/scan/kept.txt"])
            #expect(store.selectedFindings == ["fixture-cache"])
            #expect(await ReviewFixtureTransport.shared.writes(token) == ["discard"])
        }
    }

    @Test func approvedClientReviewStaysVisibleAndApprovalOnly() async throws {
        try await fixture(source: "mcp", state: "approved") { store, review, token in
            await store.refreshReviews()
            await store.openReview(review)
            #expect(store.reviewOnly)
            #expect(store.reviewPlan?.approved == true)
            #expect(ReviewDescription(review: review).status == "Approved · waiting for the client")
            #expect(await ReviewFixtureTransport.shared.writes(token).isEmpty)
        }
    }

    @Test func savedAppReviewRetainsItsRecordedContextWithoutChangingSelection() async throws {
        let context = AppReviewContext(name: "Harbor", role: "data", relation: "container-metadata", identifier: "org.fixture.Harbor")
        let item = PlanItem(path: "/SampleDisk/Library/Containers/fixture", bytes: 128, safety: "caution", action: .init(kind: "trash"), appContext: context)
        try await fixture(source: "native-app-reset", items: [item]) { store, review, token in
            #expect(ReviewDescription(review: review).title == "Harbor · app data")
            store.selectedPaths = ["/unrelated/selection"]
            await store.refreshReviews()
            await store.openReview(review)
            #expect(store.reviewPlan?.items.first?.appContext == context)
            store.reviewPlan = nil
            await store.openReview(review)
            #expect(store.reviewPlan?.items == [item])
            #expect(store.selectedPaths == ["/unrelated/selection"])
            #expect(await ReviewFixtureTransport.shared.writes(token).isEmpty)
        }
    }

    @Test func runningOrUnknownReviewsNeverBecomeExecutable() async throws {
        for state in ["running", "future-state"] {
            try await fixture(state: state) { store, review, token in
                await store.openReview(review)
                #expect(store.reviewPlan == nil)
                #expect(store.reviewQueueError != nil)
                #expect(await ReviewFixtureTransport.shared.writes(token).isEmpty)
            }
        }
    }

    @Test func legacyDiscardIsNeverAttempted() async throws {
        try await fixture { store, review, token in
            store.supportsReviewLifecycle = false
            do { try await store.discardReview(review.plan); Issue.record("legacy discard attempted") }
            catch PlanReviewError.unsupported { }
            #expect(await ReviewFixtureTransport.shared.writes(token).isEmpty)
        }
    }

    @Test func reviewChangeDoesNotReloadTheFilePage() async throws {
        try await fixture { store, review, token in
            store.section = .apps
            store.pages.loadedSections.insert(.apps)
            try await store.receive(EbbEvent(name: "plans.changed", data: Data("{}".utf8)))
            #expect(store.reviews.map(\.id) == [review.id])
            #expect(store.pages.loadedSections.contains(.apps))
            #expect(await ReviewFixtureTransport.shared.reads(token) == ["reviews"])
        }
    }

    @Test func expiredReviewsCannotSendAnApprovalOrExecutionRequest() async throws {
        try await fixture { store, review, token in
            let expired = Plan(id: review.id, created: "", expires: "2000-01-01T00:00:00Z", source: "ui")
            for approveOnly in [false, true] {
                do {
                    _ = try await store.execute(expired, approveOnly: approveOnly)
                    Issue.record("Accepted an expired review")
                } catch PlanReviewError.unavailable { }
            }
            #expect(await ReviewFixtureTransport.shared.writes(token).isEmpty)
            #expect(!store.cleaning)
        }
    }

    @Test func partialExecutionKeepsPendingSelectionsAndRemovesTheConsumedReview() async throws {
        let items = ["/scan/a.dmg", "/scan/b.dmg"].map { PlanItem(path: $0, safety: "caution", action: FindingAction(kind: "trash"), findingId: "both-files") }
        let result = PlanResult(planId: "owned-review", freed: 64, done: 1, unprocessed: 1, ops: [EbbCore.Operation(id: "owned-review-0", planId: "owned-review", path: items[0].path, action: "trash", time: "", bytes: 64, result: "done", trashUrl: "/scan/.Trash/a.dmg", logError: "disk full")])
        try await fixture(items: items, execution: result, issue: "history could not be saved") { store, review, token in
            store.selectedPaths = Set(items.map(\.path) + ["/scan/unrelated"])
            store.selectedFindings = ["both-files", "unrelated"]
            await store.refreshReviews()
            let outcome = try await store.execute(review.plan, approveOnly: false)
            #expect(outcome?.result == result)
            #expect(outcome?.attentionMessage == "history could not be saved")
            #expect(store.selectedPaths == ["/scan/b.dmg", "/scan/unrelated"])
            #expect(store.selectedFindings == ["both-files", "unrelated"])
            #expect(store.reviews.isEmpty)
            #expect(!store.cleaning)
            #expect(store.error == nil)
            #expect(await ReviewFixtureTransport.shared.writes(token) == ["approve", "execute"])
        }
    }
}
