import AppKit
import EbbCore
import XCTest
@testable import EbbDesktop

@MainActor
final class ReviewQueueCoordinatorTests: XCTestCase {
    private func button(in window: NSWindow) -> NSButton {
        let button = NSButton(title: "Reviews", target: nil, action: nil)
        window.contentView = button
        return button
    }

    func testFirstClickMovesTheListToAnotherWindow() {
        let store = EbbStore(), a = NSWindow(), b = NSWindow()
        let first = ReviewTestPopover(), second = ReviewTestPopover()
        let ca = ReviewQueueCoordinator(store: store, popover: first), cb = ReviewQueueCoordinator(store: store, popover: second)
        defer { ca.close(); cb.close() }
        let ba = button(in: a), bb = button(in: b)
        ca.toggle(ba); ca.update(anchor: ba)
        XCTAssertTrue(first.isShown)
        cb.toggle(bb); cb.update(anchor: bb); ca.update(anchor: ba)
        XCTAssertTrue(store.showReviews)
        XCTAssertTrue(store.reviewQueueOwner === b)
        XCTAssertTrue(second.isShown, "The first click in another window should open that window's list")
        first.finishClosing()
        XCTAssertTrue(store.showReviews, "The old window's close must not dismiss the new window")
        XCTAssertTrue(store.reviewQueueOwner === b)
    }

    func testReopeningDuringTheNativeCloseWaitsForItsCompletion() {
        let store = EbbStore(), window = NSWindow(), popover = ReviewTestPopover()
        let coordinator = ReviewQueueCoordinator(store: store, popover: popover)
        defer { coordinator.close() }
        let anchor = button(in: window)
        coordinator.toggle(anchor); coordinator.update(anchor: anchor)
        popover.performClose(nil) // Native Escape / outside-click close begins.
        XCTAssertFalse(store.showReviews)
        coordinator.toggle(anchor); coordinator.update(anchor: anchor)
        XCTAssertEqual(popover.presentationCount, 1, "Do not show the same popover before its native close callback")
        popover.finishClosing()
        XCTAssertTrue(store.showReviews)
        XCTAssertTrue(popover.isShown)
        XCTAssertEqual(popover.presentationCount, 2)
    }

    func testAnOldCloseCannotConsumeAnotherWindowsChosenReview() {
        let store = EbbStore(), a = NSWindow(), b = NSWindow()
        let first = ReviewTestPopover(), second = ReviewTestPopover()
        let ca = ReviewQueueCoordinator(store: store, popover: first), cb = ReviewQueueCoordinator(store: store, popover: second)
        defer { ca.close(); cb.close() }
        let ba = button(in: a), bb = button(in: b)
        ca.toggle(ba); ca.update(anchor: ba)
        store.showReviews = false; ca.update(anchor: ba)
        cb.toggle(bb); cb.update(anchor: bb)
        let review = PendingReview(plan: Plan(id: "second-window", created: "", expires: "2100-01-01T00:00:00Z", source: "ui", needsApproval: true))
        store.reviewAfterPopover = review
        store.showReviews = false; cb.update(anchor: bb)
        first.finishClosing()
        XCTAssertEqual(store.reviewAfterPopover, review)
        XCTAssertTrue(store.reviewQueueOwner === b)
    }

    func testDismantlingReleasesTheHostedStoreEvenIfTheCoordinatorIsRetained() {
        weak var released: EbbStore?
        var coordinator: ReviewQueueCoordinator?
        autoreleasepool {
            let store = EbbStore()
            released = store
            coordinator = ReviewQueueCoordinator(store: store)
            coordinator?.close()
            coordinator?.close()
        }
        XCTAssertNil(released)
        XCTAssertNotNil(coordinator)
    }

    func testDismantlingTheOwningButtonClearsPresentationAndActions() {
        let store = EbbStore(), window = NSWindow(), popover = ReviewTestPopover()
        let coordinator = ReviewQueueCoordinator(store: store, popover: popover)
        let anchor = button(in: window)
        anchor.target = coordinator
        anchor.action = #selector(ReviewQueueCoordinator.toggle(_:))
        coordinator.toggle(anchor)
        ReviewQueueButton.dismantleNSView(anchor, coordinator: coordinator)
        XCTAssertNil(anchor.target)
        XCTAssertNil(anchor.action)
        XCTAssertNil(store.reviewQueueOwner)
        XCTAssertFalse(store.showReviews)
        XCTAssertNil(popover.contentViewController)
        coordinator.toggle(anchor)
        XCTAssertFalse(store.showReviews, "A detached control must ignore a queued action")
    }

    func testDismantlingAnotherWindowPreservesTheOwnersPendingChoice() {
        let store = EbbStore(), a = NSWindow(), b = NSWindow()
        let coordinator = ReviewQueueCoordinator(store: store, popover: ReviewTestPopover())
        coordinator.update(anchor: button(in: a))
        let review = PendingReview(plan: Plan(id: "other-owner", created: "", expires: "2100-01-01T00:00:00Z", source: "ui", needsApproval: true))
        store.reviewQueueOwner = b; store.showReviews = true; store.reviewAfterPopover = review
        coordinator.close()
        XCTAssertTrue(store.showReviews)
        XCTAssertTrue(store.reviewQueueOwner === b)
        XCTAssertEqual(store.reviewAfterPopover, review)
    }

    func testAnUnattachedButtonCannotClaimTheReviewQueue() {
        let store = EbbStore()
        let coordinator = ReviewQueueCoordinator(store: store, popover: ReviewTestPopover())
        defer { coordinator.close() }
        coordinator.toggle(NSButton(title: "Reviews", target: nil, action: nil))
        XCTAssertFalse(store.showReviews)
        XCTAssertNil(store.reviewQueueOwner)
    }
}
