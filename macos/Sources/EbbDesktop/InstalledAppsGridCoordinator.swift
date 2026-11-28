import AppKit
import SwiftUI

@MainActor
final class InstalledAppsGridCoordinator: NSObject, NSCollectionViewDataSource, NSCollectionViewDelegateFlowLayout {
    var selection: Binding<String?>
    weak var grid: InstalledAppsGridView?
    private var listing = InstalledAppsListing(apps: [])
    private var running = Set<String>()
    private var captions: [String: String] = [:]
    private var context: UUID?
    private var lastSelection: String?
    private var updating = false
    private var interactive = true
    private let items = NSHashTable<AppGridItem>.weakObjects()
    private(set) var isDetached = false

    init(selection: Binding<String?>) { self.selection = selection }

    func update(listing: InstalledAppsListing, running: Set<String>, context: UUID?, captions: [String: String]) {
        guard !isDetached, let grid else { return }
        updating = true; defer { updating = false }
        let scroll = grid.enclosingScrollView as? NativeFileScrollView
        let position = scroll?.retainedPosition ?? 0
        let visible = grid.indexPathsForVisibleItems().filter {
            guard self.listing.entries.indices.contains($0.item), let frame = grid.layoutAttributesForItem(at: $0)?.frame else { return false }
            return frame.maxY > position
        }.sorted { $0.item < $1.item }
        let anchor = visible.first
        let anchorPath = anchor.map { self.listing.entries[$0.item].path }
        let offset = anchor.flatMap { grid.layoutAttributesForItem(at: $0)?.frame.minY }.map { position - $0 } ?? 0
        let dataChanged = self.listing !== listing
        let statusChanged = self.running != running || self.captions != captions
        let contextChanged = self.context != context
        let requested = selection.wrappedValue
        let selectionChanged = requested != lastSelection
        self.listing = listing; self.running = running; self.captions = captions; self.context = context
        if dataChanged { grid.reloadData(); grid.layoutSubtreeIfNeeded() }
        else if statusChanged { refreshVisible() }
        let selected = listing.row(for: requested).map { IndexPath(item: $0, section: 0) }
        let indexes: Set<IndexPath> = selected.map { [$0] } ?? []
        if grid.selectionIndexPaths != indexes { grid.selectionIndexPaths = indexes }
        if let selected, selectionChanged || contextChanged {
            scroll?.cancelRestoration(); grid.reveal(selected)
        } else if dataChanged {
            let next = anchorPath.flatMap { listing.row(for: $0) }.flatMap { grid.layoutAttributesForItem(at: IndexPath(item: $0, section: 0))?.frame.minY }
            scroll?.restore(to: contextChanged ? 0 : next.map { $0 + offset } ?? position)
        }
        lastSelection = requested
    }

    func setInteractive(_ enabled: Bool) {
        guard !isDetached else { return }
        interactive = enabled; grid?.isSelectable = enabled
        for item in grid?.visibleItems() ?? [] { item.view.setAccessibilityEnabled(enabled) }
    }
    func collectionView(_ collectionView: NSCollectionView, numberOfItemsInSection section: Int) -> Int { isDetached ? 0 : listing.entries.count }
    func collectionView(_ collectionView: NSCollectionView, itemForRepresentedObjectAt indexPath: IndexPath) -> NSCollectionViewItem {
        let item = collectionView.makeItem(withIdentifier: NSUserInterfaceItemIdentifier("app"), for: indexPath) as! AppGridItem
        items.add(item); configure(item, at: indexPath)
        return item
    }
    func collectionView(_ collectionView: NSCollectionView, layout collectionViewLayout: NSCollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> NSSize {
        let scroll = collectionView.enclosingScrollView
        // AppKit asks for sizes before it narrows the document to the inset viewport.
        let viewport = scroll.map { $0.contentView.bounds.width - $0.contentInsets.left - $0.contentInsets.right }
        let width = min(collectionView.bounds.width, viewport ?? collectionView.bounds.width)
        return NSSize(width: max(100, floor((width - 28) / 2)), height: 156)
    }
    func collectionView(_ collectionView: NSCollectionView, shouldSelectItemsAt indexPaths: Set<IndexPath>) -> Set<IndexPath> {
        interactive && !isDetached ? indexPaths : []
    }
    func collectionView(_ collectionView: NSCollectionView, didSelectItemsAt indexPaths: Set<IndexPath>) {
        guard !updating, !isDetached, interactive, collectionView === grid,
              let path = indexPaths.first, collectionView.selectionIndexPaths.contains(path), listing.entries.indices.contains(path.item) else { return }
        let value = listing.entries[path.item].path
        lastSelection = value; selection.wrappedValue = value
    }
    func collectionView(_ collectionView: NSCollectionView, willDisplay item: NSCollectionViewItem, forRepresentedObjectAt indexPath: IndexPath) {
        if let item = item as? AppGridItem { configure(item, at: indexPath) }
    }
    func collectionView(_ collectionView: NSCollectionView, didEndDisplaying item: NSCollectionViewItem, forRepresentedObjectAt indexPath: IndexPath) {
        (item as? AppGridItem)?.tile.clear()
    }

    private func configure(_ item: AppGridItem, at index: IndexPath) {
        guard !isDetached, listing.entries.indices.contains(index.item) else { item.tile.clear(); return }
        let entry = listing.entries[index.item], tile = item.tile
        tile.configure(entry, running: running.contains(entry.path), caption: captions[entry.path],
                       installationHint: listing.installationHint(for: entry.path))
        tile.selected = item.isSelected; tile.setAccessibilityEnabled(interactive)
        tile.choose = { [weak self, weak tile] in
            guard let self, let tile, !self.isDetached, self.interactive, tile.representedPath == entry.path,
                  let index = self.listing.row(for: entry.path), let grid = self.grid else { return false }
            let path = IndexPath(item: index, section: 0)
            grid.selectionIndexPaths = [path]; grid.reveal(path)
            self.lastSelection = entry.path; self.selection.wrappedValue = entry.path
            return true
        }
    }
    private func refreshVisible() {
        guard let grid else { return }
        for index in grid.indexPathsForVisibleItems() {
            if let item = grid.item(at: index) as? AppGridItem { configure(item, at: index) }
        }
    }
    func detach() {
        guard !isDetached else { return }
        isDetached = true
        for item in items.allObjects { item.tile.detach() }; items.removeAllObjects()
        grid?.cancelReveal(); grid?.delegate = nil; grid?.dataSource = nil
        grid?.reloadData(); grid = nil
        listing = InstalledAppsListing(apps: []); running = []; captions = [:]
        selection = .constant(nil); lastSelection = nil; context = nil
    }
}
