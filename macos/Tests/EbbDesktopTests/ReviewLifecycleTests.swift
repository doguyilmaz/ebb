import EbbCore
import Foundation
import Testing
@testable import EbbDesktop

@MainActor
struct ReviewLifecycleTests {
    private func fixture(source: String = "ui", state: String = "review", body: (EbbStore, PendingReview, String) async throws -> Void) async throws {
        let token = "review-" + UUID().uuidString
        let plan = Plan(id: "owned-review", created: "2026-11-14T03:00:00Z", expires: "2100-01-01T00:00:00.123456789Z", source: source, items: [PlanItem(path: "/scan/kept.txt", safety: "caution", action: FindingAction(kind: "trash"))], needsApproval: true, approved: state == "approved")
        let review = PendingReview(plan: plan, state: state)
        await ReviewFixtureTransport.shared.register(token, reviews: [review])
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
}
