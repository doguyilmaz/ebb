import AppKit
import EbbCore
import SwiftUI

@MainActor
final class NativeFileTableCoordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    let state: ExploreState
    var selection: Binding<Set<String>>
    var open: (String) -> Void = { _ in }
    var inspect: (String) -> Void = { _ in }
    var reveal: (String) -> Void = { _ in }
    var basePath = ""
    weak var table: NativeFileTableView?
    weak var header: NativeFileHeaderView?
    weak var scroll: NativeFileScrollView?
    private var rows: [FileItem] = []
    private var source: [FileItem] = []
    private var key = ""
    private var listedBytes = 1.0
    private var showsCountColumn = false
    private var updating = false

    init(state: ExploreState, selection: Binding<Set<String>>) { self.state = state; self.selection = selection }

    func update(items: [FileItem], key: String) {
        let countsVisible = table?.tableColumn(withIdentifier: NSUserInterfaceItemIdentifier("files"))?.isHidden == false
        if !countsVisible && state.tableSortColumn == "files" {
            state.tableSortColumn = "size"
            state.tableSortAscending = false
        }
        if source != items || self.key != key || showsCountColumn != countsVisible {
            let position = self.key == key ? (scroll?.contentView.bounds.minY ?? 0) : (state.tablePositions[key] ?? 0)
            updating = true
            source = items
            showsCountColumn = countsVisible
            listedBytes = max(1, items.reduce(0.0) { $0 + Double($1.alloc) })
            self.key = key
            rows = sorted(items)
            table?.reloadData()
            scroll?.contentView.scroll(to: NSPoint(x: 0, y: position))
            if let scroll { scroll.reflectScrolledClipView(scroll.contentView) }
            updating = false
        }
        syncSelection()
        if let header {
            header.sortColumn = state.tableSortColumn
            header.ascending = state.tableSortAscending
            header.needsDisplay = true
            header.needsLayout = true
        }
    }

    func didScroll(_ y: CGFloat) { if !key.isEmpty { state.tablePositions[key] = y } }
    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }
    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? { NativeFileRowView() }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard rows.indices.contains(row), let column = tableColumn else { return nil }
        let item = rows[row]
        let id = column.identifier
        if id.rawValue == "name" {
            let cell = tableView.makeView(withIdentifier: id, owner: self) as? NativeFileCell ?? NativeFileCell()
            cell.identifier = id
            cell.name.stringValue = item.name
            let parent = URL(fileURLWithPath: item.path).deletingLastPathComponent().path
            let location = parent == basePath ? DiskFormat.locationName(basePath)
                : !basePath.isEmpty && parent.hasPrefix(basePath + "/") ? String(parent.dropFirst(basePath.count + 1))
                : (parent as NSString).abbreviatingWithTildeInPath
            cell.detail.stringValue = item.kind == "dir" ? (showsCountColumn ? "" : "\(item.files.formatted()) \(item.files == 1 ? "file" : "files")") : location
            cell.symbol.image = NSImage(systemSymbolName: item.kind == "dir" ? "folder.fill" : fileSymbol(item.name), accessibilityDescription: item.kind == "dir" ? "Folder" : "File")
            cell.symbol.contentTintColor = item.kind == "dir" ? .systemBlue : .secondaryLabelColor
            cell.check.target = self
            cell.check.action = #selector(toggleCheck(_:))
            cell.check.tag = row
            cell.check.state = selection.wrappedValue.contains(item.path) ? .on : .off
            cell.check.setAccessibilityLabel("Select \(item.name)")
            cell.toolTip = item.path
            cell.needsLayout = true
            return cell
        }
        if id.rawValue == "finder" {
            let button = tableView.makeView(withIdentifier: id, owner: self) as? NSButton ?? NSButton()
            button.identifier = id
            button.isBordered = false
            button.image = NSImage(systemSymbolName: "arrow.up.forward.square", accessibilityDescription: nil)
            button.contentTintColor = .secondaryLabelColor
            button.imagePosition = .imageOnly
            button.target = self
            button.action = #selector(revealRow(_:))
            button.tag = row
            button.setAccessibilityLabel("Show \(item.name) in Finder")
            return button
        }
        let cell = tableView.makeView(withIdentifier: id, owner: self) as? NativeFileValueCell ?? NativeFileValueCell()
        cell.identifier = id
        cell.leadingInset = id.rawValue == "modified" ? 14 : 4
        cell.share = id.rawValue == "size" ? Double(item.alloc) / listedBytes : nil
        cell.toolTip = id.rawValue == "size" ? "\(Int(Double(item.alloc) / listedBytes * 100))% of listed allocated space" : nil
        let field = cell.value
        field.font = ["size", "files"].contains(id.rawValue) ? .monospacedDigitSystemFont(ofSize: 14, weight: id.rawValue == "size" ? .medium : .regular) : .systemFont(ofSize: 14)
        field.textColor = id.rawValue == "size" ? .labelColor : .secondaryLabelColor
        field.alignment = id.rawValue == "modified" ? .left : .right
        field.lineBreakMode = .byTruncatingTail
        field.stringValue = id.rawValue == "size" ? DiskFormat.bytes(item.alloc) : id.rawValue == "files" ? item.files.formatted() : DiskFormat.fileDate(item.modified)
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !updating, let table else { return }
        var picked = selection.wrappedValue.subtracting(rows.map(\.path))
        for index in table.selectedRowIndexes where rows.indices.contains(index) { picked.insert(rows[index].path) }
        if picked != selection.wrappedValue { selection.wrappedValue = picked }
        refreshChecks()
    }

    private func syncSelection() {
        guard let table else { return }
        let wanted = IndexSet(rows.indices.filter { selection.wrappedValue.contains(rows[$0].path) })
        if wanted != table.selectedRowIndexes {
            updating = true
            table.selectRowIndexes(wanted, byExtendingSelection: false)
            updating = false
        }
        refreshChecks()
    }

    private func refreshChecks() {
        guard let table else { return }
        let visible = table.rows(in: table.visibleRect)
        guard visible.location != NSNotFound else { return }
        for row in visible.location..<visible.upperBound where rows.indices.contains(row) {
            (table.view(atColumn: 0, row: row, makeIfNecessary: false) as? NativeFileCell)?.check.state = selection.wrappedValue.contains(rows[row].path) ? .on : .off
        }
    }

    func tableView(_ tableView: NSTableView, didClick tableColumn: NSTableColumn) {
        let column = tableColumn.identifier.rawValue
        guard column != "finder" else { return }
        state.tableSortAscending = column == state.tableSortColumn ? !state.tableSortAscending : column == "name"
        state.tableSortColumn = column
        updating = true
        rows = sorted(source)
        tableView.reloadData()
        updating = false
        syncSelection()
        if let header {
            header.sortColumn = column
            header.ascending = state.tableSortAscending
            header.needsDisplay = true
            header.needsLayout = true
        }
    }

    func tableViewColumnDidResize(_ notification: Notification) {
        header?.needsDisplay = true
        header?.needsLayout = true
    }

    private func sorted(_ items: [FileItem]) -> [FileItem] {
        items.sorted { first, second in
            let comparison: ComparisonResult
            switch state.tableSortColumn {
            case "name": comparison = first.name.localizedStandardCompare(second.name)
            case "files": comparison = first.files == second.files ? .orderedSame : first.files < second.files ? .orderedAscending : .orderedDescending
            case "modified": comparison = first.modified == second.modified ? .orderedSame : first.modified < second.modified ? .orderedAscending : .orderedDescending
            default: comparison = first.alloc == second.alloc ? .orderedSame : first.alloc < second.alloc ? .orderedAscending : .orderedDescending
            }
            if comparison == .orderedSame { return first.path < second.path }
            return state.tableSortAscending ? comparison == .orderedAscending : comparison == .orderedDescending
        }
    }

    @objc func openRow(_ sender: NSTableView) {
        guard rows.indices.contains(sender.clickedRow) else { return }
        let item = rows[sender.clickedRow]
        item.kind == "dir" ? open(item.path) : inspect(item.path)
    }
    @objc private func revealRow(_ sender: NSButton) { if rows.indices.contains(sender.tag) { reveal(rows[sender.tag].path) } }
    @objc private func toggleCheck(_ sender: NSButton) {
        guard rows.indices.contains(sender.tag) else { return }
        var picked = selection.wrappedValue
        let path = rows[sender.tag].path
        if picked.contains(path) { picked.remove(path) } else { picked.insert(path) }
        selection.wrappedValue = picked
        syncSelection()
    }

    func menu(row: Int) -> NSMenu? {
        guard rows.indices.contains(row) else { return nil }
        let menu = NSMenu()
        let path = rows[row].path
        for (title, selector) in [("Details", #selector(detailsMenu(_:))), ("Show in Finder", #selector(revealMenu(_:))), (selection.wrappedValue.contains(path) ? "Remove from cleanup" : "Add to cleanup", #selector(selectMenu(_:)))] {
            let item = NSMenuItem(title: title, action: selector, keyEquivalent: "")
            item.target = self
            item.representedObject = path
            menu.addItem(item)
        }
        return menu
    }
    @objc private func detailsMenu(_ item: NSMenuItem) { if let path = item.representedObject as? String { inspect(path) } }
    @objc private func revealMenu(_ item: NSMenuItem) { if let path = item.representedObject as? String { reveal(path) } }
    @objc private func selectMenu(_ item: NSMenuItem) {
        guard let path = item.representedObject as? String else { return }
        var picked = selection.wrappedValue
        if picked.contains(path) { picked.remove(path) } else { picked.insert(path) }
        selection.wrappedValue = picked
        syncSelection()
    }
    private func fileSymbol(_ name: String) -> String {
        switch (name as NSString).pathExtension.lowercased() {
        case "mov", "mp4", "mkv": "film"
        case "png", "jpg", "jpeg", "heic": "photo"
        case "dmg", "pkg", "zip": "shippingbox"
        case "pdf": "doc.richtext"
        default: "doc"
        }
    }
}
