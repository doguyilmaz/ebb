import AppKit
import SwiftUI

struct ContentsScrollAnchor: NSViewRepresentable {
    let store: EbbStore
    let path: String
    let filter: String
    let sort: ContentsSort

    func makeNSView(context: Context) -> Anchor { Anchor() }
    func updateNSView(_ view: Anchor, context: Context) {
        view.configure(store: store, path: path, filter: filter, sort: sort)
    }

    final class Anchor: NSView {
        private weak var store: EbbStore?
        private weak var scroll: NSScrollView?
        private var path = ""
        private var filter = ""
        private var sort = ContentsSort(order: .largest, unique: false)
        private var pending = true
        private var restoreScheduled = false

        func configure(store: EbbStore, path: String, filter: String, sort: ContentsSort) {
            if self.store !== store || self.path != path || self.filter != filter || self.sort != sort { pending = true }
            self.store = store
            self.path = path
            self.filter = filter
            self.sort = sort
            attach()
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            attach()
        }

        deinit { NotificationCenter.default.removeObserver(self) }

        private func attach() {
            let enclosing = window == nil ? nil : enclosingScrollView
            if scroll !== enclosing {
                NotificationCenter.default.removeObserver(self)
                scroll = enclosing
                pending = true
                if let clip = enclosing?.contentView {
                    clip.postsBoundsChangedNotifications = true
                    NotificationCenter.default.addObserver(self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: clip)
                }
            }
            guard pending, scroll != nil, !restoreScheduled else { return }
            restoreScheduled = true
            // Apply after the hosting view lays out the new folder's rows.
            DispatchQueue.main.async { [weak self] in self?.restore() }
        }

        private func restore() {
            restoreScheduled = false
            guard pending, let store, ownsViewport(in: store), let scroll, scroll.documentView != nil else { return }
            scroll.layoutSubtreeIfNeeded()
            guard ownsViewport(in: store), self.scroll === scroll else { return }
            let clip = scroll.contentView
            var proposed = clip.bounds
            proposed.origin.y = filter.isEmpty ? store.exploreState.contentsPosition(for: path, sort: sort) : 0
            clip.scroll(to: clip.constrainBoundsRect(proposed).origin)
            scroll.reflectScrolledClipView(clip)
            pending = false
            scrolled()
        }

        @objc private func scrolled() {
            guard !pending, filter.isEmpty, let store, ownsViewport(in: store), let clip = scroll?.contentView else { return }
            store.exploreState.rememberContentsPosition(clip.bounds.minY, at: path, sort: sort)
        }

        private func ownsViewport(in store: EbbStore) -> Bool {
            store.browsePath == path && store.exploreState.contentsFilter(at: path) == filter
                && store.exploreState.folderOrder == sort.order
        }
    }
}
