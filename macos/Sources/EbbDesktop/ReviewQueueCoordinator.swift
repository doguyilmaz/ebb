import AppKit
import SwiftUI

@MainActor
final class ReviewQueueCoordinator: NSObject, NSPopoverDelegate {
    private weak var store: EbbStore?
    private let popover = NSPopover()

    init(store: EbbStore) {
        self.store = store
        super.init()
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        popover.contentViewController = NSHostingController(rootView: ReviewQueuePopover(store: store))
    }

    @objc func toggle(_ button: NSButton) {
        guard let store else { return }
        store.reviewQueueOwner = button.window
        store.showReviews.toggle()
    }

    func update(anchor: NSButton) {
        guard let store else { return }
        if store.showReviews, !popover.isShown, let window = anchor.window, store.reviewQueueOwner === window {
            if let content = popover.contentViewController?.view {
                content.layoutSubtreeIfNeeded()
                popover.contentSize = content.fittingSize
            }
            popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .maxY)
        } else if !store.showReviews, popover.isShown {
            popover.performClose(nil)
        }
    }

    func popoverDidClose(_ notification: Notification) {
        guard let store else { return }
        if store.showReviews { store.showReviews = false }
        let pending = store.reviewAfterPopover
        store.reviewAfterPopover = nil
        guard let pending else { store.reviewQueueOwner = nil; return }
        // Use the actual native close callback. SwiftUI's onDisappear may
        // wait for hosting-view teardown, long after the popover disappears.
        Task { [weak store] in await store?.openReview(pending) }
    }

    func close() {
        popover.delegate = nil
        popover.performClose(nil)
    }
}
