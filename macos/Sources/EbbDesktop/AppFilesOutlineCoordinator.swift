import AppKit
import EbbCore
import SwiftUI

@MainActor
final class AppFilesOutlineCoordinator: NSObject, NSOutlineViewDataSource, NSOutlineViewDelegate {
    private enum SelectionChange { case include, keep, toggle }

    private struct SelectionCommand {
        let node: AppFileNode
        let change: SelectionChange
        let revision: Int
    }

    var selection: Binding<Set<String>>
    var reveal: (String) -> Void = { _ in }
    var inspect: (AppFileEvidenceRoute) -> Void = { _ in }
    var selectionEnabled = true {
        didSet {
            if oldValue && !selectionEnabled {
                selectionRevision &+= 1
            }
        }
    }
    weak var table: NSOutlineView?
    private var roots: [AppFileNode] = []
    private var sourceRoots: [AppFileNode] = []
    private var currentFilter = AppFileFilter()
    private var filteredSelection = Set<String>()
    private var rememberedExpansion: [String: Bool] = [:]
    private var nodesByKey: [FilePathKey: AppFileNode] = [:]
    private var selectionRevision = 0
    private weak var returnFocusNode: AppFileNode?
    private(set) var isDetached = false

    init(selection: Binding<Set<String>>) { self.selection = selection }

    func update(_ inventory: AppFileInventory, filter: AppFileFilter = .init()) {
        guard !isDetached else { return }
        let nextSelection = filter.scope == .selected ? selection.wrappedValue.intersection(inventory.removablePaths) : []
        let filterChanged = currentFilter != filter
        if filterChanged || filteredSelection != nextSelection || !sourceRoots.elementsEqual(inventory.roots, by: { $0 === $1 }) {
            selectionRevision &+= 1
            let scroll = table?.enclosingScrollView as? NativeFileScrollView
            let position = scroll?.retainedPosition ?? 0
            let rowHeight = max(1, (table?.rowHeight ?? 58) + (table?.intercellSpacing.height ?? 0))
            let topRow = max(0, Int(position / rowHeight))
            let anchor = table.flatMap { ($0.item(atRow: topRow) as? AppFileNode)?.key }
            let offset = position - CGFloat(topRow) * rowHeight
            let selectedKey = table.flatMap { table in
                table.selectedRow >= 0 ? (table.item(atRow: table.selectedRow) as? AppFileNode)?.key : nil
            }
            if !currentFilter.isActive {
                for root in roots where !root.children.isEmpty { rememberedExpansion[root.key] = table?.isItemExpanded(root) == true }
            }
            sourceRoots = inventory.roots
            currentFilter = filter
            filteredSelection = nextSelection
            roots = inventory.files(matching: filter, selection: selection.wrappedValue).roots
            nodesByKey = [:]
            var pending = roots
            while let node = pending.popLast() {
                nodesByKey[FilePathKey(path: node.key)] = node
                pending.append(contentsOf: node.children)
            }
            table?.reloadData()
            for node in roots where !node.children.isEmpty {
                if filter.isActive || (rememberedExpansion[node.key] ?? !node.removablePaths.isEmpty) { table?.expandItem(node) }
                else { table?.collapseItem(node) }
            }
            if let table {
                func visibleRow(for key: String) -> Int? {
                    guard let node = nodesByKey[FilePathKey(path: key)] else { return nil }
                    let row = table.row(forItem: node)
                    return row >= 0 ? row : nil
                }
                if let row = selectedKey.flatMap(visibleRow) {
                    table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
                } else { table.deselectAll(nil) }
                let anchorRow = anchor.flatMap(visibleRow)
                scroll?.restore(to: filterChanged ? 0 : anchorRow.map { CGFloat($0) * rowHeight + offset } ?? position)
            }
        }
        refreshChecks()
    }

    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int { (item as? AppFileNode)?.children.count ?? roots.count }
    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any { ((item as? AppFileNode)?.children ?? roots)[index] }
    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool { !(item as! AppFileNode).children.isEmpty }
    func outlineView(_ outlineView: NSOutlineView, rowViewForItem item: Any) -> NSTableRowView? { NativeFileRowView() }

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        guard let node = item as? AppFileNode, let tableColumn else { return nil }
        let id = tableColumn.identifier
        if id.rawValue == "name" {
            let cell = outlineView.makeView(withIdentifier: id, owner: self) as? AppFileNameCell ?? AppFileNameCell()
            cell.identifier = id
            cell.node = node
            cell.name.stringValue = node.title
            cell.name.font = .systemFont(ofSize: 14, weight: node.children.isEmpty ? .medium : .semibold)
            cell.detail.stringValue = detail(for: node)
            cell.detail.textColor = .secondaryLabelColor
            cell.symbol.image = NSImage(systemSymbolName: node.keptReason == nil ? node.symbol : "lock", accessibilityDescription: nil)
            cell.symbol.contentTintColor = node.keptReason != nil ? .secondaryLabelColor : node.symbol == "app.fill" ? EbbTheme.nativeTide : node.children.isEmpty ? .secondaryLabelColor : AppFileGroup(rawValue: node.title)?.nativeColor ?? EbbTheme.nativeTide
            cell.toolTip = [node.title, node.path ?? cell.detail.stringValue, node.keptReason].compactMap { $0 }.joined(separator: "\n")
            configure(cell.check, node: node)
            cell.check.target = self
            cell.check.action = #selector(toggleCheck(_:))
            return cell
        }
        if id.rawValue == "finder" || id.rawValue == "details" {
            guard node.path != nil else { return nil }
            let cell = outlineView.makeView(withIdentifier: id, owner: self) as? AppFileRevealCell ?? AppFileRevealCell()
            cell.identifier = id
            cell.node = node
            cell.button.target = self
            let details = id.rawValue == "details"
            cell.button.image = NSImage(systemSymbolName: details ? "info.circle" : "arrow.up.forward.square", accessibilityDescription: nil)
            cell.button.action = details ? #selector(showEvidence(_:)) : #selector(revealFile(_:))
            cell.button.setAccessibilityLabel(details ? "Why \(node.title) is listed" : "Show \(node.title) in Finder")
            cell.button.toolTip = details ? "Why this file is listed (⌘I)" : "Show in Finder"
            return cell
        }
        let cell = outlineView.makeView(withIdentifier: id, owner: self) as? NSTableCellView ?? NSTableCellView()
        cell.identifier = id
        if cell.textField == nil {
            let field = NSTextField(labelWithString: "")
            field.font = .monospacedDigitSystemFont(ofSize: 14, weight: .medium)
            field.alignment = .right
            field.maximumNumberOfLines = 1
            field.lineBreakMode = .byClipping
            field.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(field)
            cell.textField = field
            NSLayoutConstraint.activate([field.leadingAnchor.constraint(equalTo: cell.leadingAnchor), field.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4), field.centerYAnchor.constraint(equalTo: cell.centerYAnchor)])
        }
        cell.textField?.stringValue = node.bytes.map(DiskFormat.bytes) ?? "—"
        cell.textField?.setAccessibilityLabel(node.bytes.map(DiskFormat.bytes) ?? "Not measured")
        cell.textField?.textColor = node.keptReason == nil ? .labelColor : .secondaryLabelColor
        return cell
    }

    private func detail(for node: AppFileNode) -> String {
        if node.keptReason != nil { return node.children.isEmpty ? "Protected · " + node.detail : node.detail + " · protected" }
        if !node.children.isEmpty, currentFilter.scope != .selected, node.individualSelectionCount > 0 {
            return node.detail + " · Choose \(node.individualSelectionCount.formatted()) individually"
        }
        return node.detail
    }

    private func checkPaths(for node: AppFileNode) -> Set<String> {
        node.children.isEmpty || currentFilter.scope == .selected ? node.removablePaths : node.groupSelectionPaths
    }

    private func configure(_ check: NSButton, node: AppFileNode) {
        let paths = checkPaths(for: node)
        let picked = selection.wrappedValue
        check.isEnabled = selectionEnabled && !paths.isEmpty
        check.isHidden = paths.isEmpty
        check.allowsMixedState = true
        check.state = paths.isDisjoint(with: picked) ? .off : paths.isSubset(of: picked) ? .on : .mixed
        check.setAccessibilityLabel(currentFilter.scope == .selected ? "Deselect \(node.title) from this review" : "Select \(node.title) for removal")
        let help = node.keptReason ?? (!node.children.isEmpty && node.individualSelectionCount > 0 && currentFilter.scope != .selected
            ? "Choose the remaining files individually." : nil)
        check.setAccessibilityHelp(help)
        check.toolTip = help
    }

    private func refreshChecks() {
        guard let table else { return }
        let visible = table.rows(in: table.visibleRect)
        guard visible.location != NSNotFound else { return }
        for row in visible.location..<visible.upperBound {
            if let cell = table.view(atColumn: 0, row: row, makeIfNecessary: false) as? AppFileNameCell, let node = cell.node { configure(cell.check, node: node) }
        }
    }

    func toggle(_ node: AppFileNode) {
        applySelection(currentFilter.scope == .selected ? .keep : .toggle, to: node)
    }

    private func applySelection(_ change: SelectionChange, to node: AppFileNode) {
        guard isCurrent(node), selectionEnabled else { return }
        let paths = checkPaths(for: node)
        guard !paths.isEmpty else { return }
        let current = selection.wrappedValue
        var next = current
        if change == .keep || (change == .toggle && paths.isSubset(of: current)) {
            next.subtract(paths)
        } else {
            next.formUnion(paths)
        }
        guard next != current else { return }
        selection.wrappedValue = next
        refreshChecks()
    }

    func toggleCurrent() {
        guard let table, let node = table.item(atRow: table.selectedRow) as? AppFileNode else { return }
        toggle(node)
    }

    func copyCurrent() {
        guard !isDetached, let table, let path = (table.item(atRow: table.selectedRow) as? AppFileNode)?.path else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(path, forType: .string)
    }

    func menu(row: Int) -> NSMenu? {
        guard !isDetached, let node = table?.item(atRow: row) as? AppFileNode else { return nil }
        let menu = NSMenu()
        if node.path != nil {
            let copy = NSMenuItem(title: "Copy location", action: #selector(copyLocation(_:)), keyEquivalent: "")
            copy.representedObject = node
            copy.target = self
            menu.addItem(copy)
            let finder = NSMenuItem(title: "Show in Finder", action: #selector(revealLocation(_:)), keyEquivalent: "")
            finder.representedObject = node
            finder.target = self
            menu.addItem(finder)
        }
        let paths = checkPaths(for: node)
        if selectionEnabled && !paths.isEmpty {
            let selected = currentFilter.scope == .selected || paths.isSubset(of: selection.wrappedValue)
            let limitedGroup = !node.children.isEmpty && node.individualSelectionCount > 0 && currentFilter.scope != .selected
            let title = limitedGroup ? (selected ? "Deselect group files" : "Select group files")
                : (selected ? "Keep these files" : "Select for removal")
            let check = NSMenuItem(title: title, action: #selector(selectNode(_:)), keyEquivalent: "")
            check.representedObject = SelectionCommand(node: node, change: selected ? .keep : .include, revision: selectionRevision)
            check.target = self
            menu.addItem(check)
        }
        return menu.items.isEmpty ? nil : menu
    }

    @objc private func selectNode(_ item: NSMenuItem) {
        guard let command = item.representedObject as? SelectionCommand, command.revision == selectionRevision else { return }
        applySelection(command.change, to: command.node)
    }
    @objc private func copyLocation(_ item: NSMenuItem) {
        guard let node = item.representedObject as? AppFileNode, isCurrent(node), let path = node.path else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(path, forType: .string)
    }
    @objc private func revealLocation(_ item: NSMenuItem) {
        guard let node = item.representedObject as? AppFileNode, isCurrent(node), let path = node.path else { return }
        reveal(path)
    }

    @objc private func toggleCheck(_ sender: NSButton) {
        guard let node = (sender.superview as? AppFileNameCell)?.node else { return }
        toggle(node)
    }

    @objc private func revealFile(_ sender: NSButton) {
        guard let node = (sender.superview as? AppFileRevealCell)?.node, isCurrent(node), let path = node.path else { return }
        reveal(path)
    }

    @objc private func showEvidence(_ sender: NSButton) {
        guard let node = (sender.superview as? AppFileRevealCell)?.node, isCurrent(node), sender.window?.isVisible == true else { return }
        presentEvidence(node, fromKeyboard: NSApp.currentEvent?.type == .keyDown)
    }

    func inspectCurrent() {
        guard let table, let node = table.item(atRow: table.selectedRow) as? AppFileNode, isCurrent(node) else { return }
        presentEvidence(node, fromKeyboard: true)
    }

    private func presentEvidence(_ node: AppFileNode, fromKeyboard: Bool) {
        guard node.path != nil, table?.enclosingScrollView?.isHidden == false else { return }
        inspect(.init(node: node, fromKeyboard: fromKeyboard, restoreListFocus: { [weak self] currentNode in
            self?.returnFocusNode = currentNode
        }))
    }

    func restoreListFocusIfNeeded() {
        guard let node = returnFocusNode else { return }
        returnFocusNode = nil
        guard isCurrent(node), let table, let window = table.window else { return }
        window.makeFirstResponder(table)
    }

    private func isCurrent(_ node: AppFileNode) -> Bool { !isDetached && nodesByKey[FilePathKey(path: node.key)] === node }

    func dismantle() {
        guard !isDetached else { return }
        isDetached = true
        returnFocusNode = nil
        if let table {
            let visible = table.rows(in: table.visibleRect)
            if visible.location != NSNotFound {
                for row in visible.location..<visible.upperBound {
                    for column in 0..<table.numberOfColumns {
                        let view = table.view(atColumn: column, row: row, makeIfNecessary: false)
                        if let cell = view as? AppFileNameCell { cell.check.target = nil; cell.check.action = nil }
                        if let cell = view as? AppFileRevealCell { cell.button.target = nil; cell.button.action = nil }
                    }
                }
            }
            if let outline = table as? AppFilesOutlineView {
                outline.toggleCurrent = nil
                outline.copyCurrent = nil
                outline.inspectCurrent = nil
                outline.contextMenuProvider = nil
            }
            table.dataSource = nil
            table.delegate = nil
            table.reloadData()
        }
        table = nil
        roots = []
        sourceRoots = []
        rememberedExpansion = [:]
        filteredSelection = []
        nodesByKey = [:]
        selection = .constant([])
        reveal = { _ in }
        inspect = { _ in }
    }
}
