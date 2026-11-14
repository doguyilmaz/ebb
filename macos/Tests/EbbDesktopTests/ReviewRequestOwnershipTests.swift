import AppKit
import EbbCore
import XCTest
@testable import EbbDesktop

@MainActor
final class ReviewRequestOwnershipTests: XCTestCase {
    private func coordinator(store: EbbStore, popover: ReviewTestPopover) -> ReviewQueueCoordinator {
        let coordinator = ReviewQueueCoordinator(store: store, popover: popover)
        // Isolate presentation events from the real content's automatic refresh task.
        let content = NSViewController()
        content.view = NSView()
        NSLayoutConstraint.activate([
            content.view.widthAnchor.constraint(equalToConstant: 420),
            content.view.heightAnchor.constraint(equalToConstant: 240)
        ])
        popover.contentViewController = content
        return coordinator
    }

    private func fixture(_ body: (EbbStore, PendingReview, String) async throws -> Void) async throws {
        let token = "review-owner-" + UUID().uuidString
        let review = PendingReview(plan: Plan(id: "owned-review", created: "", expires: "2100-01-01T00:00:00Z", source: "ui", needsApproval: true))
        await ReviewFixtureTransport.shared.register(token, reviews: [review])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ReviewURLProtocol.self]
        let client = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47439/api/v1")!, token: token, session: URLSession(configuration: configuration))
        let store = EbbStore()
        store.connection = .ready(client); store.supportsReviewLifecycle = true
        do { try await body(store, review, token) }
        catch { await ReviewFixtureTransport.shared.unregister(token); throw error }
        await ReviewFixtureTransport.shared.unregister(token)
    }

    func testAChosenReviewWaitsForNativeCloseAndDoesNotExecuteCleanup() async throws {
        try await fixture { store, review, token in
            let window = NSWindow(), popover = ReviewTestPopover()
            let anchor = NSButton(title: "Reviews", target: nil, action: nil)
            window.contentView = anchor
            let coordinator = coordinator(store: store, popover: popover)
            defer { coordinator.close() }
            coordinator.toggle(anchor)
            store.reviewAfterPopover = review; store.showReviews = false
            coordinator.update(anchor: anchor)
            XCTAssertNil(coordinator.openingTask)
            XCTAssertNil(store.reviewPlan)
            popover.finishClosing()
            let opening = try XCTUnwrap(coordinator.openingTask)
            await opening.value
            XCTAssertEqual(store.reviewPlan?.id, review.id)
            XCTAssertNil(store.reviewAfterPopover)
            let writes = await ReviewFixtureTransport.shared.writes(token)
            XCTAssertTrue(writes.isEmpty, "Opening a review must not approve, discard or execute it")
        }
    }

    func testClosingTheOwnerCancelsItsPendingReviewFetch() async throws {
        try await fixture { store, review, token in
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: review.id)
            let window = NSWindow(), popover = ReviewTestPopover()
            let anchor = NSButton(title: "Reviews", target: nil, action: nil)
            window.contentView = anchor
            let coordinator = coordinator(store: store, popover: popover)
            coordinator.toggle(anchor)
            store.reviewAfterPopover = review; store.showReviews = false
            coordinator.update(anchor: anchor); popover.finishClosing()
            let opening = try XCTUnwrap(coordinator.openingTask)
            await gate.waitUntilHeld()
            coordinator.close()
            await opening.value
            XCTAssertNil(store.reviewPlan)
            XCTAssertNil(store.reviewQueueError)
            XCTAssertNil(store.busyAction)
            XCTAssertNil(store.reviewQueueOwner)
            XCTAssertFalse(store.showReviews)
        }
    }

    func testAnUncancelledReadFromThePreviousWindowCannotOpenOrReportAnError() async throws {
        for fails in [false, true] {
            try await fixture { store, review, token in
                let a = NSWindow(), b = NSWindow()
                store.reviewQueueOwner = a
                let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: review.id)
                let pending = Task { await store.openReview(review, owner: a) }
                await gate.waitUntilHeld()
                store.reviewQueueOwner = b; store.showReviews = true
                if fails { await ReviewFixtureTransport.shared.failReads(token, message: "Old window failed") }
                await gate.release(); await pending.value
                XCTAssertNil(store.reviewPlan)
                XCTAssertNil(store.reviewQueueError)
                XCTAssertNil(store.busyAction)
                XCTAssertTrue(store.reviewQueueOwner === b)
                XCTAssertTrue(store.showReviews)
            }
        }
    }

    func testAnOldConnectionFailureCannotReplaceTheNewConnectionsMessage() async throws {
        try await fixture { store, _, token in
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "reviews")
            let pending = Task { await store.refreshReviews() }
            await gate.waitUntilHeld()
            let replacement = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47439/api/v1")!, token: "replacement")
            store.connection = .ready(replacement)
            store.reviewQueueError = "Current connection message"
            await ReviewFixtureTransport.shared.failReads(token, message: "Old connection failed")
            await gate.release(); await pending.value
            XCTAssertEqual(store.reviewQueueError, "Current connection message")
        }
    }

    func testClosingTheErrorListCancelsItsPendingRefreshAtNativeCompletion() async throws {
        try await fixture { store, review, token in
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "reviews")
            await ReviewFixtureTransport.shared.failReads(token, message: "Review is unavailable")
            let window = NSWindow(), popover = ReviewTestPopover()
            let anchor = NSButton(title: "Reviews", target: nil, action: nil)
            window.contentView = anchor
            let coordinator = coordinator(store: store, popover: popover)
            defer { coordinator.close() }
            coordinator.toggle(anchor)
            store.reviewAfterPopover = review; store.showReviews = false
            coordinator.update(anchor: anchor); popover.finishClosing()
            let opening = try XCTUnwrap(coordinator.openingTask)
            await gate.waitUntilHeld()
            coordinator.update(anchor: anchor) // The read failure returns to the list.
            XCTAssertTrue(popover.isShown)
            popover.performClose(nil); popover.finishClosing()
            XCTAssertTrue(opening.isCancelled, "Native close must cancel its owned read without waiting for a SwiftUI update")
            await gate.release(); await opening.value
            XCTAssertNil(store.reviewPlan)
            XCTAssertNil(store.busyAction)
            XCTAssertFalse(store.showReviews)
        }
    }
}
