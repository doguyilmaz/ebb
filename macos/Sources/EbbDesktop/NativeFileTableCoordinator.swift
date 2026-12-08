import AppKit
import EbbCore
import SwiftUI

@MainActor
final class NativeFileTableCoordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    private enum CleanupAction { case add, remove, toggle }

    private struct MenuCommand {
        enum Action {
            case details(FileItem)
            case reveal(String)
            case cleanup(FilePathSet, CleanupAction)
        }
        let revision: Int
        let action: Action
    }

    private static var symbolCache: [String: NSImage] = [:]
    private static let finderImage = NSImage(systemSymbolName: "arrow.up.forward.square", accessibilityDescription: nil)
    private static let openImage = NSImage(systemSymbolName: "chevron.right", accessibilityDescription: nil)
    private static let detailsImage = NSImage(systemSymbolName: "info.circle", accessibilityDescription: nil)

    private static func symbolImage(named name: String, accessibilityDescription: String) -> NSImage? {
        if let cached = symbolCache[name] { return cached }
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: accessibilityDescription) else { return nil }
        symbolCache[name] = image
        return image
    }

    let state: ExploreState
    var selection: Binding<FilePathSet>
    var open: (String) -> Void = { _ in }
    var inspect: (FileItem) -> Void = { _ in }
    var reveal: (String) -> Void = { _ in }
    var allowsLiveFileActions: () -> Bool = { true }
    var basePath = "" {
        didSet {
            guard !FilePathKey.matches(basePath, oldValue) else { return }
            basePrefix = basePath.isEmpty || basePath.hasSuffix("/") ? basePath : basePath + "/"
        }
    }
    private var basePrefix = ""
    weak var table: NativeFileTableView?
    weak var header: NativeFileHeaderView?
    weak var scroll: NativeFileScrollView?
    private var rows = FileTableRows()
    private(set) var pendingSort: Task<Void, Never>?
    private var key = ""
    private var displayedBasePath = ""
    private var displayedDirectory: DirectoryQuery?
    private var displayedFilter = ""
    private var pendingReturnBranch: String?
    private var showsCountColumn = false
    private var updating = false
    private var highlightedPaths: FilePathSet = []
    private var displayedCleanupSelection: FilePathSet?
    private var displayedLiveActions = false
    private var isInteractive = true
    private var menuRevision = 0
    var displayedContext: String { key }

    init(state: ExploreState, selection: Binding<FilePathSet>) { self.state = state; self.selection = selection }

    func update(items: [FileItem], key: String, directory: DirectoryQuery? = nil, filter: String = "") {
        let countsVisible = table?.tableColumn(withIdentifier: NSUserInterfaceItemIdentifier("files"))?.isHidden == false
        if !countsVisible && state.tableSortColumn == "files" {
            state.tableSortColumn = "size"
            state.tableSortAscending = false
        }
        let columnsChanged = showsCountColumn != countsVisible
        let sameDirectoryScope = switch (displayedDirectory, directory) {
        case (nil, nil): true
        case (let previous?, let incoming?): incoming.sharesScope(with: previous)
        default: false
        }
        let sameContext = FilePathKey.matches(self.key, key) && sameDirectoryScope
        let filterChanged = !displayedFilter.utf8.elementsEqual(filter.utf8)
        displayedFilter = filter
        if filterChanged { pendingReturnBranch = nil }
        if !sameContext || !FilePathKey.matches(displayedBasePath, basePath) || columnsChanged || !reuseRows(for: items) {
            pendingSort?.cancel()
            pendingSort = nil
            let position = FilePathKey.matches(self.key, key) && !filterChanged ? (scroll?.retainedPosition ?? 0)
                : state.tablePosition(for: key, path: basePath, filter: filter)
            if !sameContext {
                pendingReturnBranch = nil
                if sameDirectoryScope, let previous = displayedDirectory, let directory {
                    pendingReturnBranch = FolderBreadcrumb.branch(containing: previous.path, under: directory.path)
                }
            }
            menuRevision &+= 1
            if !sameContext { highlightedPaths.removeAll() }
            updating = true
            displayedBasePath = basePath
            displayedDirectory = directory
            showsCountColumn = countsVisible
            self.key = key
            rows = state.tableRows(for: items)
            table?.reloadData()
            let departedRow = pendingReturnBranch.flatMap { path in rows.firstIndex { $0.path.utf8.elementsEqual(path.utf8) && $0.kind == "dir" } }
            if let departedRow { highlightedPaths = [rows[departedRow].path] }
            scroll?.restore(to: position, revealingRow: departedRow)
            updating = false
            restoreHighlight()
            refreshChecks(force: true)
        } else {
            if filterChanged { scroll?.restore(to: state.tablePosition(for: key, path: basePath, filter: filter)) }
            refreshChecks()
        }
        if columnsChanged { header?.invalidateColumns() }
        header?.showSort(state.tableSortColumn, ascending: state.tableSortAscending)
    }

    func didScroll(_ y: CGFloat) {
        guard !updating, !key.isEmpty else { return }
        pendingReturnBranch = nil
        state.rememberTablePosition(y, for: key, path: displayedBasePath, filter: displayedFilter)
    }

    private func reuseRows(for items: [FileItem]) -> Bool {
        if rows.source.sharesFileStorage(with: items) { return true }
        guard let rebound = rows.reusingOrder(for: items) else { return false }
        if let cached = state.cachedFileRows, cached.sort == rows.sort,
           cached.source.sharesFileStorage(with: rows.source) {
            state.cachedFileRows = rebound
        }
        rows = rebound
        return true
    }
    private func hasNameDetail(_ item: FileItem) -> Bool {
        if item.cleanupProtection != nil { return true }
        if item.kind == "dir" { return !(showsCountColumn || item.usesRecordedDetails) }
        return !FilePathKey.matches(parentPath(of: item.path), basePath)
    }
    private func nameDetail(for item: FileItem) -> String {
        let location: String
        if item.kind == "dir" {
            location = showsCountColumn || item.usesRecordedDetails ? "" : "\(item.files.formatted()) \(item.files == 1 ? "file" : "files")"
        } else {
            let parent = parentPath(of: item.path)
            location = FilePathKey.matches(parent, basePath) ? ""
                : !basePrefix.isEmpty && parent.utf8.starts(with: basePrefix.utf8) ? String(decoding: parent.utf8.dropFirst(basePrefix.utf8.count), as: UTF8.self)
                : (parent as NSString).abbreviatingWithTildeInPath
        }
        guard let protection = item.cleanupProtection, protection != .topLevelFolder else { return location }
        return location.isEmpty ? protection.title : protection.title + " · " + location
    }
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
            cell.name.stringValue = item.name
            let protection = item.cleanupProtection
            cell.detail.stringValue = nameDetail(for: item)
            let image = Self.symbolImage(named: isDir ? "folder.fill" : fileSymbol(item.name), accessibilityDescription: isDir ? "Folder" : "File")
            if cell.symbol.image !== image { cell.symbol.image = image }
            let tint: NSColor = isDir ? EbbTheme.nativeTide : .secondaryLabelColor
            if cell.symbol.contentTintColor != tint { cell.symbol.contentTintColor = tint }
            cell.check.filePath = item.path
            cell.check.toolTip = protection == nil ? "Select for removal" : "Remove from cleanup selection"
            cell.check.setAccessibilityLabel(protection == nil ? "Select \(item.name) for removal" : "Remove \(item.name) from cleanup selection")
            cell.protectedMark.toolTip = protection?.explanation
            cell.protectedMark.setAccessibilityLabel(protection?.title)
            updateCheck(cell, item: item, selected: selection.wrappedValue.contains(item.path),
                        canAdd: isInteractive && allowsLiveFileActions())
            cell.toolTip = protection.map { item.path + "\n" + $0.explanation } ?? item.path
            if isNew || hadDetail != !cell.detail.stringValue.isEmpty { cell.needsLayout = true }
            return cell
        }
        if id.rawValue == "open" || id.rawValue == "finder" {
            let isFinder = id.rawValue == "finder"
            let button: NativeFileActionButton
            if let reused = tableView.makeView(withIdentifier: id, owner: self) as? NativeFileActionButton {
                button = reused
            } else {
                button = NativeFileActionButton()
                button.identifier = id
                button.isBordered = false
                button.imagePosition = .imageOnly
                button.target = self
                button.action = isFinder ? #selector(revealRow(_:)) : #selector(openItemFromRow(_:))
            }
            button.filePath = item.path
            if isFinder {
                button.image = Self.finderImage
                button.contentTintColor = .secondaryLabelColor
                button.isEnabled = isInteractive && !item.usesRecordedDetails && allowsLiveFileActions()
                button.toolTip = item.usesRecordedDetails ? item.cleanupProtection?.explanation : "Show in Finder"
                button.setAccessibilityLabel("Show \(item.name) in Finder")
            } else {
                let opensFolder = item.kind == "dir" && !item.usesRecordedDetails
                button.image = opensFolder ? Self.openImage : Self.detailsImage
                button.contentTintColor = opensFolder ? EbbTheme.nativeTide : .secondaryLabelColor
                button.isEnabled = isInteractive
                button.toolTip = opensFolder ? "Open folder" : "Show details"
                button.setAccessibilityLabel(opensFolder ? "Open folder \(item.name)" : "Details for \(item.name)")
                button.setAccessibilityHelp(item.path)
            }
            return button
        }
        let cell = tableView.makeView(withIdentifier: id, owner: self) as? NativeFileValueCell ?? NativeFileValueCell()
        cell.identifier = id
        cell.leadingInset = id.rawValue == "modified" ? NativeFileColumnLayout.modifiedLeading : 4
        cell.reservesSecondaryLine = hasNameDetail(item)
        cell.setSizeShare(id.rawValue == "size" && !item.usesRecordedDetails && rows.count > 1 && rows.listedBytes > 0 ? Double(item.alloc) / rows.listedBytes : nil)
        let field = cell.value
        field.font = ["size", "files"].contains(id.rawValue) ? .monospacedDigitSystemFont(ofSize: 14, weight: id.rawValue == "size" ? .medium : .regular) : .systemFont(ofSize: 14)
        field.textColor = id.rawValue == "size" ? .labelColor : .secondaryLabelColor
        field.alignment = id.rawValue == "modified" ? .left : .right
        field.lineBreakMode = .byTruncatingTail
        switch id.rawValue {
        case "size": field.stringValue = item.usesRecordedDetails ? "—" : DiskFormat.bytes(item.alloc)
        case "files": field.stringValue = item.usesRecordedDetails ? "—" : item.files.formatted()
        default:
            field.stringValue = DiskFormat.fileDate(item.modified)
            field.toolTip = item.modified > 0 && !DiskFormat.hasFileDate(item.modified)
                ? "The recorded date is in the future, so ebb does not show it." : nil
        }
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !updating, let table else { return }
        highlightedPaths = FilePathSet(table.selectedRowIndexes.compactMap { rows.indices.contains($0) ? rows[$0].path : nil })
    }

    private func restoreHighlight() {
        guard let table else { return }
        var wanted = IndexSet()
        if !highlightedPaths.isEmpty {
            for index in rows.indices where highlightedPaths.contains(rows[index].path) {
                wanted.insert(index)
            }
            highlightedPaths = FilePathSet(wanted.map { rows[$0].path })
        }
        if wanted != table.selectedRowIndexes {
            updating = true
            table.selectRowIndexes(wanted, byExtendingSelection: false)
            updating = false
        }
    }

    private func refreshChecks(force: Bool = false) {
        guard let table else { return }
        let picked = selection.wrappedValue
        let canAdd = isInteractive && allowsLiveFileActions()
        guard force || displayedCleanupSelection != picked || displayedLiveActions != canAdd else { return }
        displayedCleanupSelection = picked
        displayedLiveActions = canAdd
        let openColumn = table.column(withIdentifier: NSUserInterfaceItemIdentifier("open"))
        let finderColumn = table.column(withIdentifier: NSUserInterfaceItemIdentifier("finder"))
        table.enumerateAvailableRowViews { _, row in
            guard rows.indices.contains(row) else { return }
            let item = rows[row]
            if let cell = table.view(atColumn: 0, row: row, makeIfNecessary: false) as? NativeFileCell {
                updateCheck(cell, item: item, selected: picked.contains(item.path), canAdd: canAdd)
            }
            if openColumn >= 0, let open = table.view(atColumn: openColumn, row: row, makeIfNecessary: false) as? NativeFileActionButton,
               open.isEnabled != isInteractive {
                open.isEnabled = isInteractive
            }
            let canReveal = canAdd && !item.usesRecordedDetails
            if finderColumn >= 0, let finder = table.view(atColumn: finderColumn, row: row, makeIfNecessary: false) as? NativeFileActionButton,
               finder.isEnabled != canReveal {
                finder.isEnabled = canReveal
            }
        }
    }

    private func updateCheck(_ cell: NativeFileCell, item: FileItem, selected: Bool, canAdd: Bool) {
        let showsProtection = item.cleanupProtection != nil && !selected
        let state: NSControl.StateValue = selected ? .on : .off
        let enabled = isInteractive && !showsProtection && (selected || canAdd)
        if cell.check.state != state { cell.check.state = state }
        if cell.check.isHidden != showsProtection { cell.check.isHidden = showsProtection }
        if cell.check.isEnabled != enabled { cell.check.isEnabled = enabled }
        if cell.protectedMark.isHidden == showsProtection { cell.protectedMark.isHidden = !showsProtection }
    }

    func tableView(_ tableView: NSTableView, didClick tableColumn: NSTableColumn) {
        guard isInteractive, !tableColumn.title.isEmpty else { return }
        let column = tableColumn.identifier.rawValue
        state.tableSortAscending = column == state.tableSortColumn ? !state.tableSortAscending : column == "name"
        state.tableSortColumn = column
        pendingSort?.cancel()
        pendingSort = nil
        header?.showSort(column, ascending: state.tableSortAscending)
        let items = rows.source
        let inventory = state.fileSortInventory(for: items)
        if let sort = state.pendingFileSort(for: inventory) {
            pendingSort = Task { [weak self] in
                guard let ordered = try? await FileTableRows.prepare(inventory, sort: sort), !Task.isCancelled,
                      let self, let table = self.table, self.state.fileTableSort == sort else { return }
                self.pendingSort = nil
                self.state.cachedFileRows = ordered
                self.applySort(self.state.tableRows(for: items), to: table)
            }
        } else {
            applySort(state.tableRows(for: items), to: tableView)
        }
    }

    private func applySort(_ ordered: FileTableRows, to tableView: NSTableView) {
        updating = true
        rows = ordered
        tableView.reloadData()
        updating = false
        restoreHighlight()
        refreshChecks(force: true)
    }

    func tableViewColumnDidResize(_ notification: Notification) {
        header?.invalidateColumns()
    }

    @objc func openRow(_ sender: NSTableView) {
        guard isInteractive, rows.indices.contains(sender.clickedRow) else { return }
        openItem(rows[sender.clickedRow])
    }
    @objc private func openItemFromRow(_ sender: NativeFileActionButton) {
        guard isInteractive, let table else { return }
        let row = table.row(for: sender)
        guard rows.indices.contains(row), rows[row].path.utf8.elementsEqual(sender.filePath.utf8) else { return }
        openItem(rows[row])
    }
    private func openItem(_ item: FileItem) {
        item.kind == "dir" && !item.usesRecordedDetails ? open(item.path) : inspect(item)
    }
    @objc private func revealRow(_ sender: NativeFileActionButton) {
        guard isInteractive, allowsLiveFileActions(), let row = table?.row(for: sender),
              rows.indices.contains(row), rows[row].path.utf8.elementsEqual(sender.filePath.utf8), !rows[row].usesRecordedDetails else { return }
        reveal(sender.filePath)
    }
    @objc private func toggleCheck(_ sender: NativeFileActionButton) {
        guard let row = table?.row(for: sender), rows.indices.contains(row),
              rows[row].path.utf8.elementsEqual(sender.filePath.utf8) else { return }
        changeCleanup([rows[row].path], action: .toggle)
    }

    func handleKey(_ event: NSEvent) -> Bool {
        guard isInteractive, event.modifierFlags.intersection([.command, .control, .option]).isEmpty else { return false }
        if event.keyCode == 49 {
            if !event.isARepeat { changeCleanup(highlightedPaths, action: .toggle) }
            return true
        }
        if event.keyCode == 36 || event.keyCode == 76 {
            guard let row = table?.selectedRow, rows.indices.contains(row) else { return false }
            openItem(rows[row])
            return true
        }
        return false
    }

    private func changeCleanup(_ paths: FilePathSet, action: CleanupAction) {
        guard isInteractive, !paths.isEmpty else { return }
        let previous = selection.wrappedValue
        var picked = previous
        let addable = paths.subtracting(rows.protectedPaths)
        let canAdd = allowsLiveFileActions()
        if action == .remove || (action == .toggle && (!canAdd || addable.isSubset(of: previous))) {
            picked.subtract(paths)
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
        addItem("Details", .details(rows[row]))
        let canAdd = allowsLiveFileActions()
        if canAdd, !rows[row].usesRecordedDetails { addItem("Show in Finder", .reveal(path)) }
        menu.addItem(.separator())
        let paths = highlightedPaths
        let addable = paths.subtracting(rows.protectedPaths)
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
        case .details(let file): inspect(file)
        case .reveal(let path): if allowsLiveFileActions() { reveal(path) }
        case .cleanup(let paths, let action): changeCleanup(paths, action: action)
        }
    }

    func close() {
        pendingSort?.cancel()
        pendingSort = nil
        setInteractive(false)
        table?.delegate = nil
        table?.dataSource = nil
        table?.target = nil
        table?.contextMenuProvider = nil
        table?.keyHandler = nil
        header?.close()
        scroll?.didScroll = nil
        selection = .constant([])
        open = { _ in }; inspect = { _ in }; reveal = { _ in }
        allowsLiveFileActions = { false }
        displayedCleanupSelection = nil
        rows = FileTableRows(); highlightedPaths = []
    }

    func setInteractive(_ enabled: Bool) {
        guard isInteractive != enabled else { return }
        isInteractive = enabled
        if !enabled { menuRevision &+= 1 }
        table?.isEnabled = enabled
        header?.needsLayout = true
        refreshChecks(force: true)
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
