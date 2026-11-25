import AppKit
import SwiftUI

struct ContentsScrollAnchor: NSViewRepresentable {
    let store: EbbStore
    let path: String

    func makeNSView(context: Context) -> Anchor { Anchor() }
    func updateNSView(_ view: Anchor, context: Context) { view.configure(store: store, path: path) }

    final class Anchor: NSView {
        private weak var store: EbbStore?
        private weak var scroll: NSScrollView?
        private var path = ""
        private var pending = true
        private var restoreScheduled = false

        func configure(store: EbbStore, path: String) {
            if self.store !== store || self.path != path { pending = true }
            self.store = store
            self.path = path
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
            guard pending, let store, store.browsePath == path, let scroll, scroll.documentView != nil else { return }
            scroll.layoutSubtreeIfNeeded()
            guard store.browsePath == path, self.scroll === scroll else { return }
            let clip = scroll.contentView
            var proposed = clip.bounds
            proposed.origin.y = store.exploreState.contentsPosition(for: path)
            clip.scroll(to: clip.constrainBoundsRect(proposed).origin)
            scroll.reflectScrolledClipView(clip)
            pending = false
            scrolled()
        }

        @objc private func scrolled() {
            guard !pending, let store, store.browsePath == path, let clip = scroll?.contentView else { return }
            store.exploreState.rememberContentsPosition(clip.bounds.minY, at: path)
        }
    }
}
