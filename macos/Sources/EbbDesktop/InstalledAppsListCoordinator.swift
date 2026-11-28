import AppKit
import EbbCore
import SwiftUI

@MainActor
final class InstalledAppsListCoordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    var selection: Binding<String?>
    weak var table: NSTableView?
    private var listing = InstalledAppsListing(apps: [])
    private var running: Set<String> = []
    private var captions: [String: String] = [:]
    private var updating = false
    private var lastSelection: String?
    private var context: UUID?
    private var isInteractive = true
    private let cells = NSHashTable<InstalledAppListCell>.weakObjects()
    private(set) var isDetached = false

    init(selection: Binding<String?>) { self.selection = selection }

    func update(listing: InstalledAppsListing, running: Set<String>, context: UUID? = nil, captions: [String: String] = [:]) {
        guard !isDetached else { return }
        updating = true
        defer { updating = false }
        let scroll = table?.enclosingScrollView
        let position = (scroll as? NativeFileScrollView)?.retainedPosition ?? scroll?.contentView.bounds.minY ?? 0
        let height = max(1, (table?.rowHeight ?? 66) + (table?.intercellSpacing.height ?? 0))
        let top = max(0, Int(position / height))
        let anchor = self.listing.entries.indices.contains(top) ? self.listing.entries[top].path : nil
        let offset = position - CGFloat(top) * height
        let dataChanged = self.listing !== listing
        let statusChanged = self.running != running || self.captions != captions
        let requested = selection.wrappedValue
        let selectionChanged = requested != lastSelection
        let contextChanged = context != self.context
        self.context = context
        self.listing = listing; self.running = running; self.captions = captions
        if dataChanged { table?.reloadData() }
        else if statusChanged { refreshRunning() }
        let index = listing.row(for: requested) ?? -1
        if table?.selectedRow != index { table?.selectRowIndexes(index < 0 ? [] : IndexSet(integer: index), byExtendingSelection: false) }
        if index >= 0 && (selectionChanged || contextChanged) {
            (scroll as? NativeFileScrollView)?.cancelRestoration()
            table?.scrollRowToVisible(index)
        }
        else if dataChanged, let scroll {
            let retained = contextChanged ? 0 : anchor.flatMap { listing.row(for: $0) }.map { CGFloat($0) * height + offset } ?? position
            if let native = scroll as? NativeFileScrollView { native.restore(to: retained) }
            else { scroll.contentView.scroll(to: CGPoint(x: 0, y: retained)); scroll.reflectScrolledClipView(scroll.contentView) }
        }
        lastSelection = requested
    }

    private func refreshRunning() {
        guard let table else { return }
        let visible = table.rows(in: table.visibleRect)
        guard visible.location != NSNotFound else { return }
        for row in visible.location..<visible.upperBound where listing.entries.indices.contains(row) {
            let entry = listing.entries[row]
            if let cell = table.view(atColumn: 0, row: row, makeIfNecessary: false) as? InstalledAppListCell {
                configure(cell, for: entry)
            }
        }
    }

    func setInteractive(_ value: Bool) {
        guard !isDetached else { return }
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
        cell.configure(entry: entry, running: running.contains(entry.path), caption: captions[entry.path],
                       installationHint: listing.installationHint(for: entry.path))
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !updating, !isDetached, isInteractive, let row = table?.selectedRow, listing.entries.indices.contains(row) else { return }
        lastSelection = listing.entries[row].path
        selection.wrappedValue = listing.entries[row].path
    }

    func detach() {
        guard !isDetached else { return }
        isDetached = true
        for cell in cells.allObjects { cell.detach() }; cells.removeAllObjects()
        table?.delegate = nil; table?.dataSource = nil
        if let native = table as? NativeFileTableView { native.contextMenuProvider = nil; native.keyHandler = nil }
        table?.reloadData(); table = nil
        listing = InstalledAppsListing(apps: []); running = []; captions = [:]; selection = .constant(nil); lastSelection = nil; context = nil
    }
}
