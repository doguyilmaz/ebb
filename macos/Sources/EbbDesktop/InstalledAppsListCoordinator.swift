import AppKit
import EbbCore
import SwiftUI

@MainActor
final class InstalledAppsListCoordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    var selection: Binding<String?>
    weak var table: NSTableView?
    private var listing = InstalledAppsListing(apps: [])
    private var running: Set<String> = []
    private var cachedIconsOnly = false
    private var captions: [FilePathKey: String] = [:]
    private var updating = false
    private var lastSelection: String?
    private var context: UUID?
    private var isInteractive = true
    private let cells = NSHashTable<InstalledAppListCell>.weakObjects()
    private(set) var isDetached = false

    private let readingPosition: AppLibraryReadingPosition?

    init(selection: Binding<String?>, position: AppLibraryReadingPosition? = nil) {
        self.selection = selection
        readingPosition = position
    }

    func update(listing: InstalledAppsListing, running: Set<String>, context: UUID? = nil, captions: [FilePathKey: String] = [:], cachedIconsOnly: Bool = false) {
        guard !isDetached else { return }
        let requested = selection.wrappedValue
        let selectionChanged = !FilePathKey.matches(requested, lastSelection)
        let index = listing.row(for: requested) ?? -1
        guard self.listing !== listing || context != self.context || selectionChanged ||
              table?.selectedRow != index || self.running != running || self.captions != captions ||
              self.cachedIconsOnly != cachedIconsOnly else { return }
        updating = true
        defer { updating = false }
        let scroll = table?.enclosingScrollView
        let position = (scroll as? NativeFileScrollView)?.retainedPosition ?? scroll?.contentView.bounds.minY ?? 0
        let height = max(1, (table?.rowHeight ?? 66) + (table?.intercellSpacing.height ?? 0))
        let top = max(0, Int(position / height))
        let anchor = self.listing.entries.indices.contains(top) ? self.listing.entries[top].path : nil
        let offset = position - CGFloat(top) * height
        let iconModeChanged = self.cachedIconsOnly != cachedIconsOnly
        self.cachedIconsOnly = cachedIconsOnly
        let dataChanged = self.listing !== listing
        let previousRunning = self.running, previousCaptions = self.captions
        let contextChanged = context != self.context
        let returning = self.listing.entries.isEmpty ? readingPosition?.row(in: listing, context: context, selection: requested) : nil
        self.context = context
        self.listing = listing; self.running = running; self.captions = captions
        if dataChanged { table?.reloadData() }
        else if iconModeChanged || previousRunning != running || previousCaptions != captions {
            table?.enumerateAvailableRowViews { rowView, row in
                guard listing.entries.indices.contains(row), let cell = rowView.view(atColumn: 0) as? InstalledAppListCell else { return }
                let entry = listing.entries[row]
                if iconModeChanged || previousCaptions[FilePathKey(path: entry.path)] != captions[FilePathKey(path: entry.path)] { self.configure(cell, for: entry) }
                else if previousRunning.contains(entry.path) != running.contains(entry.path) { cell.setRunning(running.contains(entry.path)) }
            }
        }
        if table?.selectedRow != index { table?.selectRowIndexes(index < 0 ? [] : IndexSet(integer: index), byExtendingSelection: false) }
        if let returning, let native = scroll as? NativeFileScrollView {
            native.restore(to: CGFloat(returning.index) * height + returning.offset)
        } else if index >= 0 && (selectionChanged || contextChanged) {
            (scroll as? NativeFileScrollView)?.cancelRestoration()
            // A new table already starts on its first row. Avoid forcing layout before it has a viewport.
            if index != 0 || position > 0 { table?.scrollRowToVisible(index) }
        }
        else if dataChanged, let scroll {
            let retained = contextChanged ? 0 : anchor.flatMap { listing.row(for: $0) }.map { CGFloat($0) * height + offset } ?? position
            if let native = scroll as? NativeFileScrollView { native.restore(to: retained) }
            else { scroll.contentView.scroll(to: CGPoint(x: 0, y: retained)); scroll.reflectScrolledClipView(scroll.contentView) }
        }
        lastSelection = requested
    }

    func setInteractive(_ value: Bool) {
        guard !isDetached, isInteractive != value else { return }
        isInteractive = value; table?.isEnabled = value
    }
    func selectionShouldChange(in tableView: NSTableView) -> Bool { isInteractive && !isDetached }
    func numberOfRows(in tableView: NSTableView) -> Int { listing.entries.count }
    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? { NativeFileRowView() }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard !isDetached, listing.entries.indices.contains(row) else { return nil }
        let id = NSUserInterfaceItemIdentifier("app")
        let cell = tableView.makeView(withIdentifier: id, owner: self) as? InstalledAppListCell ?? InstalledAppListCell()
        cell.identifier = id; cells.add(cell)
        configure(cell, for: listing.entries[row])
        return cell
    }

    private func configure(_ cell: InstalledAppListCell, for entry: ApplicationLibraryEntry) {
        cell.configure(entry: entry, running: running.contains(entry.path), caption: captions[FilePathKey(path: entry.path)],
                       installationHint: listing.installationHint(for: entry.path), cachedIconOnly: cachedIconsOnly)
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !updating, !isDetached, isInteractive, let row = table?.selectedRow, listing.entries.indices.contains(row) else { return }
        lastSelection = listing.entries[row].path
        selection.wrappedValue = listing.entries[row].path
    }

    func detach() {
        guard !isDetached else { return }
        if let table, let scroll = table.enclosingScrollView as? NativeFileScrollView {
            let y = scroll.retainedPosition
            let height = max(1, table.rowHeight + table.intercellSpacing.height)
            let index = max(0, Int(y / height))
            if listing.entries.indices.contains(index) {
                readingPosition?.remember(context: context, selection: lastSelection, path: listing.entries[index].path,
                                          offset: y - CGFloat(index) * height)
            }
        }
        isDetached = true
        for cell in cells.allObjects { cell.detach() }; cells.removeAllObjects()
        table?.delegate = nil; table?.dataSource = nil
        if let native = table as? NativeFileTableView { native.contextMenuProvider = nil; native.keyHandler = nil }
        table?.reloadData(); table = nil
        listing = InstalledAppsListing(apps: []); running = []; captions = [:]; selection = .constant(nil); lastSelection = nil; context = nil
    }
}
