import AppKit
import SwiftUI

@MainActor
final class ReviewQueueCoordinator: NSObject, NSPopoverDelegate {
    private weak var store: EbbStore?
    private let popover: NSPopover
    private weak var anchor: NSButton?
    private weak var workspaceWindow: NSWindow?
    private var isClosing = false
    private var isDetached = false
    private(set) var openingTask: Task<Void, Never>?

    init(store: EbbStore, popover: NSPopover = NSPopover()) {
        self.store = store
        self.popover = popover
        super.init()
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        popover.contentViewController = NSHostingController(rootView: ReviewQueuePopover(store: store).tint(EbbTheme.tideFill))
    }

    @objc func toggle(_ button: NSButton) {
        guard !isDetached, let store, let window = button.window, window.attachedSheet == nil else { return }
        anchor = button
        workspaceWindow = window
        if store.reviewQueueOwner === window, store.showReviews {
            store.showReviews = false
        } else {
            openingTask?.cancel()
            openingTask = nil
            store.reviewAfterPopover = nil
            store.reviewQueueOwner = window
            store.showReviews = true
        }
        update(anchor: button)
    }

    func update(anchor: NSButton) {
        guard !isDetached, let store else { return }
        self.anchor = anchor
        if let window = anchor.window { workspaceWindow = window }
        let ownsQueue = workspaceWindow != nil && store.reviewQueueOwner === workspaceWindow
        if !ownsQueue {
            openingTask?.cancel()
            openingTask = nil
        }
        if store.showReviews, ownsQueue {
            guard !popover.isShown, !isClosing, anchor.window != nil else { return }
            if let content = popover.contentViewController?.view {
                content.layoutSubtreeIfNeeded()
                popover.contentSize = content.fittingSize
            }
            popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .maxY)
        } else if popover.isShown, !isClosing {
            popover.performClose(nil)
        }
    }

    func popoverWillClose(_ notification: Notification) {
        guard notification.object as? NSPopover === popover, !isDetached else { return }
        isClosing = true
        guard let store, workspaceWindow != nil, store.reviewQueueOwner === workspaceWindow else { return }
        if store.showReviews { store.showReviews = false }
    }

    func popoverDidClose(_ notification: Notification) {
        guard notification.object as? NSPopover === popover, !isDetached else { return }
        isClosing = false
        guard let store, let owner = workspaceWindow, store.reviewQueueOwner === owner else { return }
        if store.showReviews, let anchor, anchor.window === owner {
            update(anchor: anchor)
            return
        }
        let pending = store.reviewAfterPopover
        store.reviewAfterPopover = nil
        store.showReviews = false
        guard let pending else {
            store.reviewQueueOwner = nil
            openingTask?.cancel()
            openingTask = nil
            return
        }
        // Present the sheet only after AppKit confirms its popover finished closing.
        openingTask?.cancel()
        openingTask = Task { [weak store, weak owner] in
            guard let store, let owner else { return }
            await store.openReview(pending, owner: owner)
        }
    }

    func close() {
        guard !isDetached else { return }
        isDetached = true
        openingTask?.cancel()
        openingTask = nil
        if let store, workspaceWindow != nil, store.reviewQueueOwner === workspaceWindow {
            store.reviewAfterPopover = nil
            store.showReviews = false
            store.reviewQueueOwner = nil
        }
        popover.delegate = nil
        popover.animates = false
        popover.performClose(nil)
        popover.contentViewController = nil
        anchor = nil
        workspaceWindow = nil
        store = nil
    }
}
