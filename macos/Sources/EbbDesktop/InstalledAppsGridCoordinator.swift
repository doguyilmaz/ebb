import AppKit
import SwiftUI

@MainActor
final class InstalledAppsGridCoordinator: NSObject, NSCollectionViewDataSource, NSCollectionViewDelegate {
    var selection: Binding<String?>
    weak var grid: InstalledAppsGridView?
    private var listing = InstalledAppsListing(apps: [])
    private var running = Set<String>()
    private var captions: [FilePathKey: String] = [:]
    private var context: UUID?
    private var lastSelection: String?
    private var updating = false
    private var interactive = true
    private let items = NSHashTable<AppGridItem>.weakObjects()
    private(set) var isDetached = false

    private let readingPosition: AppLibraryReadingPosition?

    init(selection: Binding<String?>, position: AppLibraryReadingPosition? = nil) {
        self.selection = selection
        readingPosition = position
    }

    func update(listing: InstalledAppsListing, running: Set<String>, context: UUID?, captions: [FilePathKey: String]) {
        guard !isDetached, let grid else { return }
        updating = true; defer { updating = false }
        let scroll = grid.enclosingScrollView as? NativeFileScrollView
        let dataChanged = self.listing !== listing
        let previousRunning = self.running, previousCaptions = self.captions
        let contextChanged = self.context != context
        let requested = selection.wrappedValue
        let selected = listing.row(for: requested).map { IndexPath(item: $0, section: 0) }
        let reveal = selected != nil && (!FilePathKey.matches(requested, lastSelection) || contextChanged)
        let position = dataChanged ? scroll?.retainedPosition ?? 0 : 0
        let anchor = dataChanged && !contextChanged && !reveal ? readingAnchor(in: grid, at: position) : nil
        let returning = self.listing.entries.isEmpty ? readingPosition?.row(in: listing, context: context, selection: requested) : nil
        self.listing = listing; self.running = running; self.captions = captions; self.context = context
        if dataChanged { grid.reloadData(); grid.layoutSubtreeIfNeeded() }
        else if previousRunning != running || previousCaptions != captions {
            for index in grid.indexPathsForVisibleItems() {
                guard listing.entries.indices.contains(index.item), let item = grid.item(at: index) as? AppGridItem else { continue }
                let path = listing.entries[index.item].path
                if previousCaptions[FilePathKey(path: path)] != captions[FilePathKey(path: path)] { configure(item, at: index) }
                else if previousRunning.contains(path) != running.contains(path) { item.tile.setRunning(running.contains(path)) }
            }
        }
        let indexes: Set<IndexPath> = selected.map { [$0] } ?? []
        if grid.selectionIndexPaths != indexes { grid.selectionIndexPaths = indexes }
        if let returning {
            scroll?.cancelRestoration()
            grid.reveal(IndexPath(item: returning.index, section: 0), atOffset: returning.offset)
        } else if let selected, reveal {
            scroll?.cancelRestoration(); grid.reveal(selected)
        } else if dataChanged {
            let next = anchor.flatMap { anchor -> CGFloat? in
                guard let row = listing.row(for: anchor.path),
                      let frame = grid.layoutAttributesForItem(at: IndexPath(item: row, section: 0))?.frame else { return nil }
                return frame.minY + anchor.offset
            }
            scroll?.restore(to: contextChanged ? 0 : next ?? position)
        }
        lastSelection = requested
    }

    func setInteractive(_ enabled: Bool) {
        guard !isDetached, interactive != enabled else { return }
        interactive = enabled; grid?.isSelectable = enabled
        for item in grid?.visibleItems() ?? [] { item.view.setAccessibilityEnabled(enabled) }
    }
    func collectionView(_ collectionView: NSCollectionView, numberOfItemsInSection section: Int) -> Int { isDetached ? 0 : listing.entries.count }
    func collectionView(_ collectionView: NSCollectionView, itemForRepresentedObjectAt indexPath: IndexPath) -> NSCollectionViewItem {
        let item = collectionView.makeItem(withIdentifier: NSUserInterfaceItemIdentifier("app"), for: indexPath) as! AppGridItem
        items.add(item); configure(item, at: indexPath)
        return item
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
        tile.configure(entry, running: running.contains(entry.path), caption: captions[FilePathKey(path: entry.path)],
                       installationHint: listing.installationHint(for: entry.path))
        tile.selected = item.isSelected; tile.setAccessibilityEnabled(interactive)
        tile.choose = { [weak self, weak tile] in
            guard let self, let tile, !self.isDetached, self.interactive, FilePathKey.matches(tile.representedPath, entry.path),
                  let index = self.listing.row(for: entry.path), let grid = self.grid else { return false }
            let path = IndexPath(item: index, section: 0)
            grid.selectionIndexPaths = [path]; grid.reveal(path)
            self.lastSelection = entry.path; self.selection.wrappedValue = entry.path
            return true
        }
    }
    private func readingAnchor(in grid: NSCollectionView, at position: CGFloat) -> (path: String, offset: CGFloat)? {
        var first: (row: Int, top: CGFloat)?
        for index in grid.indexPathsForVisibleItems() {
            guard index.item < (first?.row ?? Int.max), listing.entries.indices.contains(index.item),
                  let frame = grid.layoutAttributesForItem(at: index)?.frame, frame.maxY > position else { continue }
            first = (index.item, frame.minY)
        }
        return first.map { (listing.entries[$0.row].path, position - $0.top) }
    }
    func detach() {
        guard !isDetached else { return }
        if let grid, let scroll = grid.enclosingScrollView as? NativeFileScrollView,
           let anchor = readingAnchor(in: grid, at: scroll.retainedPosition) {
            readingPosition?.remember(context: context, selection: lastSelection, path: anchor.path, offset: anchor.offset)
        }
        isDetached = true
        for item in items.allObjects { item.tile.detach() }; items.removeAllObjects()
        grid?.cancelReveal(); grid?.delegate = nil; grid?.dataSource = nil
        grid?.reloadData(); grid = nil
        listing = InstalledAppsListing(apps: []); running = []; captions = [:]
        selection = .constant(nil); lastSelection = nil; context = nil
    }
}
