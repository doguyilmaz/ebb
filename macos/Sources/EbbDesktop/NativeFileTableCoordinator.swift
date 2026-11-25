import AppKit
import EbbCore
import SwiftUI

@MainActor
final class NativeFileTableCoordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    private enum CleanupAction { case add, remove, toggle }

    private struct MenuCommand {
        enum Action {
            case details(String)
            case reveal(String)
            case cleanup(Set<String>, CleanupAction)
        }
        let revision: Int
        let action: Action
    }

    private static var symbolCache: [String: NSImage] = [:]
    private static let finderImage = NSImage(systemSymbolName: "arrow.up.forward.square", accessibilityDescription: nil)

    private static func symbolImage(named name: String, accessibilityDescription: String) -> NSImage? {
        if let cached = symbolCache[name] { return cached }
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: accessibilityDescription) else { return nil }
        symbolCache[name] = image
        return image
    }

    let state: ExploreState
    var selection: Binding<Set<String>>
    var open: (String) -> Void = { _ in }
    var inspect: (String) -> Void = { _ in }
    var reveal: (String) -> Void = { _ in }
    var allowsLiveFileActions: () -> Bool = { true }
    var basePath = "" {
        didSet {
            guard basePath != oldValue else { return }
            baseLocationName = DiskFormat.locationName(basePath)
            basePrefix = basePath.isEmpty || basePath.hasSuffix("/") ? basePath : basePath + "/"
        }
    }
    private var baseLocationName = DiskFormat.locationName("")
    private var basePrefix = ""
    weak var table: NativeFileTableView?
    weak var header: NativeFileHeaderView?
    weak var scroll: NativeFileScrollView?
    private var rows: [FileItem] = []
    private var rowPaths: Set<String> = []
    private var protectedPaths: Set<String> = []
    private var source: [FileItem] = []
    private var key = ""
    private var listedBytes = 0.0
    private var showsCountColumn = false
    private var updating = false
    private var highlightedPaths: Set<String> = []
    private var isInteractive = true
    private var menuRevision = 0
    var displayedContext: String { key }

    init(state: ExploreState, selection: Binding<Set<String>>) { self.state = state; self.selection = selection }

    func update(items: [FileItem], key: String) {
        let countsVisible = table?.tableColumn(withIdentifier: NSUserInterfaceItemIdentifier("files"))?.isHidden == false
        if !countsVisible && state.tableSortColumn == "files" {
            state.tableSortColumn = "size"
            state.tableSortAscending = false
        }
        if source != items || self.key != key || showsCountColumn != countsVisible {
            let position = self.key == key ? (scroll?.retainedPosition ?? 0) : (state.tablePositions[key] ?? 0)
            menuRevision &+= 1
            rowPaths = Set(items.lazy.map(\.path))
            protectedPaths = Set(items.lazy.filter { $0.cleanupProtection != nil }.map(\.path))
            highlightedPaths = self.key == key ? highlightedPaths.intersection(rowPaths) : []
            updating = true
            source = items
            showsCountColumn = countsVisible
            listedBytes = items.reduce(0.0) { $0 + Double($1.alloc) }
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
            let cell: NativeFileCell
            let isNew: Bool
            if let reused = tableView.makeView(withIdentifier: id, owner: self) as? NativeFileCell {
                cell = reused
                isNew = false
            } else {
                cell = NativeFileCell()
                cell.identifier = id
                cell.check.target = self
                cell.check.action = #selector(toggleCheck(_:))
                isNew = true
            }
            let isDir = item.kind == "dir"
            let hadDetail = !cell.detail.stringValue.isEmpty
            let newDetail: String
            if isDir {
                newDetail = showsCountColumn ? "" : "\(item.files.formatted()) \(item.files == 1 ? "file" : "files")"
            } else {
                let parent = parentPath(of: item.path)
                newDetail = parent == basePath ? baseLocationName
                    : !basePrefix.isEmpty && parent.hasPrefix(basePrefix) ? String(parent.dropFirst(basePrefix.count))
                    : (parent as NSString).abbreviatingWithTildeInPath
            }
            cell.name.stringValue = item.name
            let protection = item.cleanupProtection
            cell.detail.stringValue = protection.map { newDetail.isEmpty ? $0.title : $0.title + " · " + newDetail } ?? newDetail
            let image = Self.symbolImage(named: isDir ? "folder.fill" : fileSymbol(item.name), accessibilityDescription: isDir ? "Folder" : "File")
            if cell.symbol.image !== image { cell.symbol.image = image }
            let tint: NSColor = isDir ? EbbTheme.nativeTide : .secondaryLabelColor
            if cell.symbol.contentTintColor != tint { cell.symbol.contentTintColor = tint }
            cell.check.filePath = item.path
            cell.check.toolTip = protection == nil ? "Include in cleanup review" : "Remove from cleanup selection"
            cell.check.setAccessibilityLabel(protection == nil ? "Include \(item.name) in cleanup" : "Remove \(item.name) from cleanup selection")
            cell.protectedMark.toolTip = protection?.explanation
            cell.protectedMark.setAccessibilityLabel(protection?.title)
            updateCheck(cell, item: item)
            cell.toolTip = protection.map { item.path + "\n" + $0.explanation } ?? item.path
            if isNew || hadDetail != !cell.detail.stringValue.isEmpty { cell.needsLayout = true }
            return cell
        }
        if id.rawValue == "finder" {
            let button: NativeFileActionButton
            if let reused = tableView.makeView(withIdentifier: id, owner: self) as? NativeFileActionButton {
                button = reused
            } else {
                button = NativeFileActionButton()
                button.identifier = id
                button.isBordered = false
                button.image = Self.finderImage
                button.contentTintColor = .secondaryLabelColor
                button.imagePosition = .imageOnly
                button.target = self
                button.action = #selector(revealRow(_:))
            }
            button.filePath = item.path
            button.isEnabled = isInteractive && allowsLiveFileActions()
            button.setAccessibilityLabel("Show \(item.name) in Finder")
            return button
        }
        let cell = tableView.makeView(withIdentifier: id, owner: self) as? NativeFileValueCell ?? NativeFileValueCell()
        cell.identifier = id
        cell.leadingInset = id.rawValue == "modified" ? 14 : 4
        cell.setSizeShare(id.rawValue == "size" && listedBytes > 0 ? Double(item.alloc) / listedBytes : nil)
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
            if let cell = table.view(atColumn: 0, row: row, makeIfNecessary: false) as? NativeFileCell {
                updateCheck(cell, item: rows[row])
            }
            (table.view(atColumn: table.numberOfColumns - 1, row: row, makeIfNecessary: false) as? NativeFileActionButton)?.isEnabled = isInteractive && allowsLiveFileActions()
        }
    }

    private func updateCheck(_ cell: NativeFileCell, item: FileItem) {
        let selected = selection.wrappedValue.contains(item.path)
        let showsProtection = item.cleanupProtection != nil && !selected
        cell.check.state = selected ? .on : .off
        cell.check.isHidden = showsProtection
        cell.check.isEnabled = isInteractive && !showsProtection && (selected || allowsLiveFileActions())
        cell.protectedMark.isHidden = !showsProtection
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
        if isInteractive, allowsLiveFileActions(), rowPaths.contains(sender.filePath) { reveal(sender.filePath) }
    }
    @objc private func toggleCheck(_ sender: NativeFileActionButton) {
        changeCleanup([sender.filePath], action: .toggle)
    }

    func handleKey(_ event: NSEvent) -> Bool {
        guard isInteractive, event.modifierFlags.intersection([.command, .control, .option]).isEmpty else { return false }
        if event.keyCode == 49 {
            if !event.isARepeat { changeCleanup(highlightedPaths, action: .toggle) }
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

    private func changeCleanup(_ paths: Set<String>, action: CleanupAction) {
        guard isInteractive else { return }
        let valid = paths.intersection(rowPaths)
        guard !valid.isEmpty else { return }
        let previous = selection.wrappedValue
        var picked = previous
        let addable = valid.subtracting(protectedPaths)
        let canAdd = allowsLiveFileActions()
        if action == .remove || (action == .toggle && (!canAdd || addable.isSubset(of: previous))) {
            picked.subtract(valid)
        } else if canAdd {
            picked.formUnion(addable)
        }
        guard picked != previous else { return }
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
        func addItem(_ title: String, _ action: MenuCommand.Action) {
            let item = NSMenuItem(title: title, action: #selector(performMenuCommand(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = MenuCommand(revision: menuRevision, action: action)
            menu.addItem(item)
        }
        addItem("Details", .details(path))
        let canAdd = allowsLiveFileActions()
        if canAdd { addItem("Show in Finder", .reveal(path)) }
        menu.addItem(.separator())
        let paths = highlightedPaths.intersection(rowPaths)
        let addable = paths.subtracting(protectedPaths)
        let selected = paths.intersection(selection.wrappedValue)
        if canAdd, !addable.isSubset(of: selected) {
            let title = addable.count == 1 ? "Add to cleanup" : "Add \(addable.count) items to cleanup"
            addItem(title, .cleanup(addable, .add))
        } else if !selected.isEmpty {
            let title = selected.count == 1 ? "Remove from cleanup" : "Remove \(selected.count) items from cleanup"
            addItem(title, .cleanup(selected, .remove))
        } else {
            let reason = paths.count == 1 ? rows[row].cleanupProtection?.title : nil
            menu.addItem(NSMenuItem(title: reason ?? (canAdd ? "Kept by protection" : "Saved scan"), action: nil, keyEquivalent: ""))
        }
        return menu
    }

    @objc private func performMenuCommand(_ item: NSMenuItem) {
        guard isInteractive, let command = item.representedObject as? MenuCommand,
              command.revision == menuRevision else { return }
        switch command.action {
        case .details(let path): inspect(path)
        case .reveal(let path): if allowsLiveFileActions() { reveal(path) }
        case .cleanup(let paths, let action): changeCleanup(paths, action: action)
        }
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
        allowsLiveFileActions = { false }
        rows = []; rowPaths = []; protectedPaths = []; source = []; highlightedPaths = []
    }

    func setInteractive(_ enabled: Bool) {
        guard isInteractive != enabled else { return }
        isInteractive = enabled
        if !enabled { menuRevision &+= 1 }
        table?.isEnabled = enabled
        header?.needsLayout = true
        refreshChecks()
    }
    private func parentPath(of path: String) -> String {
        var bytes = path.utf8[...]
        let slash: UInt8 = 0x2f
        while bytes.last == slash && bytes.index(before: bytes.endIndex) != bytes.startIndex {
            bytes = bytes.dropLast()
        }
        guard let separator = bytes.lastIndex(of: slash) else { return "." }
        return separator == bytes.startIndex ? "/" : String(decoding: bytes[..<separator], as: UTF8.self)
    }

    private func fileSymbol(_ name: String) -> String {
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex else { return "doc" }
        return switch name[name.index(after: dot)...].lowercased() {
        case "mov", "mp4", "mkv": "film"
        case "png", "jpg", "jpeg", "heic": "photo"
        case "dmg", "pkg", "zip": "shippingbox"
        case "pdf": "doc.richtext"
        default: "doc"
        }
    }
}
