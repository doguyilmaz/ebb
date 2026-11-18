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
    private var highlightedPaths: Set<String> = []
    private var isInteractive = true

    init(state: ExploreState, selection: Binding<Set<String>>) { self.state = state; self.selection = selection }

    func update(items: [FileItem], key: String) {
        let countsVisible = table?.tableColumn(withIdentifier: NSUserInterfaceItemIdentifier("files"))?.isHidden == false
        if !countsVisible && state.tableSortColumn == "files" {
            state.tableSortColumn = "size"
            state.tableSortAscending = false
        }
        if source != items || self.key != key || showsCountColumn != countsVisible {
            let position = self.key == key ? (scroll?.retainedPosition ?? 0) : (state.tablePositions[key] ?? 0)
            highlightedPaths = self.key == key ? highlightedPaths.intersection(items.map(\.path)) : []
            updating = true
            source = items
            showsCountColumn = countsVisible
            listedBytes = max(1, items.reduce(0.0) { $0 + Double($1.alloc) })
            self.key = key
            rows = sorted(items)
            table?.reloadData()
            scroll?.restore(to: position)
            updating = false
        }
        syncHighlight()
        if let header {
            header.sortColumn = state.tableSortColumn
            header.ascending = state.tableSortAscending
            header.needsDisplay = true
            header.needsLayout = true
        }
    }

    func didScroll(_ y: CGFloat) { if !updating && !key.isEmpty { state.tablePositions[key] = y } }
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
            cell.check.filePath = item.path
            cell.check.state = selection.wrappedValue.contains(item.path) ? .on : .off
            cell.check.isEnabled = isInteractive
            cell.check.setAccessibilityLabel("Include \(item.name) in cleanup")
            cell.check.toolTip = "Include in cleanup review"
            cell.toolTip = item.path
            cell.needsLayout = true
            return cell
        }
        if id.rawValue == "finder" {
            let button = tableView.makeView(withIdentifier: id, owner: self) as? NativeFileActionButton ?? NativeFileActionButton()
            button.identifier = id
            button.isBordered = false
            button.image = NSImage(systemSymbolName: "arrow.up.forward.square", accessibilityDescription: nil)
            button.contentTintColor = .secondaryLabelColor
            button.imagePosition = .imageOnly
            button.target = self
            button.action = #selector(revealRow(_:))
            button.filePath = item.path
            button.isEnabled = isInteractive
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
        highlightedPaths = Set(table.selectedRowIndexes.compactMap { rows.indices.contains($0) ? rows[$0].path : nil })
    }

    private func syncHighlight() {
        guard let table else { return }
        let wanted = IndexSet(rows.indices.filter { highlightedPaths.contains(rows[$0].path) })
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
            if let check = (table.view(atColumn: 0, row: row, makeIfNecessary: false) as? NativeFileCell)?.check {
                check.state = selection.wrappedValue.contains(rows[row].path) ? .on : .off
                check.isEnabled = isInteractive
            }
            (table.view(atColumn: table.numberOfColumns - 1, row: row, makeIfNecessary: false) as? NativeFileActionButton)?.isEnabled = isInteractive
        }
    }

    func tableView(_ tableView: NSTableView, didClick tableColumn: NSTableColumn) {
        guard isInteractive else { return }
        let column = tableColumn.identifier.rawValue
        guard column != "finder" else { return }
        state.tableSortAscending = column == state.tableSortColumn ? !state.tableSortAscending : column == "name"
        state.tableSortColumn = column
        updating = true
        rows = sorted(source)
        tableView.reloadData()
        updating = false
        syncHighlight()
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
        guard isInteractive, rows.indices.contains(sender.clickedRow) else { return }
        let item = rows[sender.clickedRow]
        item.kind == "dir" ? open(item.path) : inspect(item.path)
    }
    @objc private func revealRow(_ sender: NativeFileActionButton) {
        if isInteractive, rows.contains(where: { $0.path == sender.filePath }) { reveal(sender.filePath) }
    }
    @objc private func toggleCheck(_ sender: NativeFileActionButton) {
        toggleCleanup([sender.filePath])
    }

    func handleKey(_ event: NSEvent) -> Bool {
        guard isInteractive, event.modifierFlags.intersection([.command, .control, .option]).isEmpty else { return false }
        if event.keyCode == 49 {
            if !event.isARepeat { toggleCleanup(rows.filter { highlightedPaths.contains($0.path) }.map(\.path)) }
            return true
        }
        if event.keyCode == 36 || event.keyCode == 76 {
            guard let row = table?.selectedRow, rows.indices.contains(row) else { return false }
            let item = rows[row]
            item.kind == "dir" ? open(item.path) : inspect(item.path)
            return true
        }
        return false
    }

    private func toggleCleanup(_ paths: [String]) {
        let valid = Set(paths).intersection(rows.map(\.path))
        guard isInteractive, !valid.isEmpty else { return }
        var picked = selection.wrappedValue
        if valid.isSubset(of: picked) { picked.subtract(valid) } else { picked.formUnion(valid) }
        selection.wrappedValue = picked
        refreshChecks()
    }

    func menu(row: Int) -> NSMenu? {
        guard isInteractive, rows.indices.contains(row) else { return nil }
        if table?.selectedRowIndexes.contains(row) != true {
            table?.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
            highlightedPaths = [rows[row].path]
        }
        let menu = NSMenu()
        let path = rows[row].path
        for (title, selector) in [("Details", #selector(detailsMenu(_:))), ("Show in Finder", #selector(revealMenu(_:)))] {
            let item = NSMenuItem(title: title, action: selector, keyEquivalent: "")
            item.target = self
            item.representedObject = path
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let paths = rows.filter { highlightedPaths.contains($0.path) }.map(\.path)
        let removing = Set(paths).isSubset(of: selection.wrappedValue)
        let title = paths.count == 1 ? (removing ? "Remove from cleanup" : "Add to cleanup") : (removing ? "Remove \(paths.count) items from cleanup" : "Add \(paths.count) items to cleanup")
        let item = NSMenuItem(title: title, action: #selector(selectMenu(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = paths
        menu.addItem(item)
        return menu
    }
    @objc private func detailsMenu(_ item: NSMenuItem) { if isInteractive, let path = item.representedObject as? String { inspect(path) } }
    @objc private func revealMenu(_ item: NSMenuItem) { if isInteractive, let path = item.representedObject as? String { reveal(path) } }
    @objc private func selectMenu(_ item: NSMenuItem) {
        guard let paths = item.representedObject as? [String] else { return }
        toggleCleanup(paths)
    }

    func close() {
        setInteractive(false)
        table?.delegate = nil
        table?.dataSource = nil
        table?.target = nil
        table?.contextMenuProvider = nil
        table?.keyHandler = nil
        header?.onSort = { _ in }
        scroll?.didScroll = nil
        selection = .constant([])
        open = { _ in }; inspect = { _ in }; reveal = { _ in }
        rows = []; source = []; highlightedPaths = []
    }

    func setInteractive(_ enabled: Bool) {
        guard isInteractive != enabled else { return }
        isInteractive = enabled
        table?.isEnabled = enabled
        header?.needsLayout = true
        refreshChecks()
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
