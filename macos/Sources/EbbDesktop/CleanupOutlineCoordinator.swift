import AppKit
import EbbCore
import SwiftUI

@MainActor
final class CleanupOutlineCoordinator: NSObject, NSOutlineViewDataSource, NSOutlineViewDelegate {
    var selection: Binding<Set<String>>
    var expanded: Binding<Set<String>>
    var inspect: (String) -> Void = { _ in }
    var showLocations: () -> Void = {}
    weak var table: CleanupOutlineView?
    weak var scroll: NativeFileScrollView?
    private var previous: [[EbbCore.FindingView]] = []
    private var roots: [CleanupOutlineNode] = []
    private var nodes: [String: CleanupOutlineNode] = [:]
    private var updating = false
    private var highlightedKey: String?
    private(set) var isDetached = false

    init(selection: Binding<Set<String>>, expanded: Binding<Set<String>>) { self.selection = selection; self.expanded = expanded }

    func update(_ groups: [CleanupGroup], highlightedKey: String?) {
        guard !isDetached, let table else { return }
        updating = true
        defer { updating = false }
        self.highlightedKey = highlightedKey
        let input = groups.map(\.findings)
        let changed = previous != input
        let offset = scroll?.retainedPosition ?? 0
        if changed {
            previous = input; roots = groups.map { CleanupOutlineNode(group: $0) }
            nodes = [:]
            for root in roots { nodes[root.key] = root; for child in root.children { nodes[child.key] = child } }
            table.reloadData()
        }
        for root in roots {
            let wanted = expanded.wrappedValue.contains(root.category)
            if wanted != table.isItemExpanded(root) {
                if wanted { table.expandItem(root) } else { table.collapseItem(root) }
            }
        }
        if let highlightedKey, let node = nodes[highlightedKey], table.row(forItem: node) >= 0 {
            let row = table.row(forItem: node)
            if table.selectedRow != row { table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false) }
        } else { table.deselectAll(nil) }
        if changed { scroll?.restore(to: offset) }
        refreshChecks()
    }

    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int { (item as? CleanupOutlineNode)?.children.count ?? roots.count }
    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any { ((item as? CleanupOutlineNode)?.children ?? roots)[index] }
    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool { (item as? CleanupOutlineNode)?.children.isEmpty == false }
    func outlineView(_ outlineView: NSOutlineView, rowViewForItem item: Any) -> NSTableRowView? { NativeFileRowView() }

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        guard let node = item as? CleanupOutlineNode, let id = tableColumn?.identifier else { return nil }
        if id.rawValue == "name" {
            let cell = outlineView.makeView(withIdentifier: id, owner: self) as? CleanupNameCell ?? CleanupNameCell()
            cell.identifier = id; cell.key = node.key
            cell.name.stringValue = node.title
            cell.name.textColor = .labelColor
            let category = !node.children.isEmpty
            cell.name.font = .systemFont(ofSize: category ? 15 : 14, weight: category ? .semibold : .medium)
            cell.detail.stringValue = node.detail
            cell.detail.textColor = .secondaryLabelColor
            cell.symbol.isHidden = !category
            cell.symbol.image = category ? NSImage(systemSymbolName: EbbCategory.symbol(node.category), accessibilityDescription: nil) : nil
            cell.symbol.contentTintColor = EbbTheme.nativePalette[0]
            cell.needsLayout = true
            cell.toolTip = node.title + "\n" + node.detail
            configure(cell.check, node: node)
            cell.check.target = self; cell.check.action = #selector(toggleCheck(_:))
            return cell
        }
        let cell = outlineView.makeView(withIdentifier: id, owner: self) as? NativeFileValueCell ?? NativeFileValueCell()
        cell.identifier = id
        cell.value.stringValue = DiskFormat.bytes(node.bytes)
        cell.value.font = .monospacedDigitSystemFont(ofSize: 14, weight: .medium)
        cell.value.alignment = .right; cell.value.textColor = .labelColor
        return cell
    }

    func outlineViewSelectionDidChange(_ notification: Notification) {
        guard !updating, !isDetached, let table, let node = table.item(atRow: table.selectedRow) as? CleanupOutlineNode else { return }
        highlightedKey = node.key
        inspect(node.key)
    }
    func outlineViewItemDidExpand(_ notification: Notification) { changedExpansion(notification, expanded: true) }
    func outlineViewItemDidCollapse(_ notification: Notification) { changedExpansion(notification, expanded: false) }
    private func changedExpansion(_ notification: Notification, expanded value: Bool) {
        guard !updating, !isDetached, let node = notification.userInfo?["NSObject"] as? CleanupOutlineNode else { return }
        if value { expanded.wrappedValue.insert(node.category) } else { expanded.wrappedValue.remove(node.category) }
        if !value, node.children.contains(where: { $0.key == highlightedKey }) {
            highlightedKey = node.key
            if let table { table.selectRowIndexes(IndexSet(integer: table.row(forItem: node)), byExtendingSelection: false) }
            inspect(node.key)
        }
    }

    private func configure(_ button: NSButton, node: CleanupOutlineNode) {
        let selected = node.eligibleIDs.intersection(selection.wrappedValue)
        button.isEnabled = !node.eligibleIDs.isEmpty
        button.state = selected.isEmpty ? .off : selected == node.eligibleIDs ? .on : .mixed
        button.setAccessibilityLabel("Select \(node.title) for review")
        button.setAccessibilityHelp(node.eligibleIDs.isEmpty ? "Ignored items and guidance aren’t selected for removal." : nil)
    }
    private func refreshChecks() {
        guard let table else { return }
        let range = table.rows(in: table.visibleRect)
        guard range.location != NSNotFound else { return }
        for row in range.location..<range.upperBound {
            if let cell = table.view(atColumn: 0, row: row, makeIfNecessary: false) as? CleanupNameCell, let key = cell.key, let node = nodes[key] { configure(cell.check, node: node) }
        }
    }
    func toggle(_ key: String) {
        guard !isDetached, let node = nodes[key], !node.eligibleIDs.isEmpty else { return }
        var next = selection.wrappedValue
        if node.eligibleIDs.isSubset(of: next) { next.subtract(node.eligibleIDs) } else { next.formUnion(node.eligibleIDs) }
        selection.wrappedValue = next; refreshChecks()
    }
    func toggleCurrent() { if let table, let key = (table.item(atRow: table.selectedRow) as? CleanupOutlineNode)?.key { toggle(key) } }
    @objc private func toggleCheck(_ sender: NSButton) { if let key = (sender.superview as? CleanupNameCell)?.key { toggle(key) } }
    @objc func openLocations(_ sender: Any?) {
        guard !isDetached, let table, let node = table.item(atRow: table.selectedRow) as? CleanupOutlineNode else { return }
        if case .finding = node.content { showLocations() }
        else if node.children.count == 1 { showLocations() }
        else if table.isItemExpanded(node) { table.collapseItem(node) } else { table.expandItem(node) }
    }
    func menu(row: Int) -> NSMenu? {
        guard !isDetached, let node = table?.item(atRow: row) as? CleanupOutlineNode, !node.eligibleIDs.isEmpty else { return nil }
        let menu = NSMenu()
        let item = NSMenuItem(title: node.eligibleIDs.isSubset(of: selection.wrappedValue) ? "Keep these items" : "Select for review", action: #selector(toggleMenu(_:)), keyEquivalent: "")
        item.representedObject = node.key; item.target = self; menu.addItem(item)
        return menu
    }
    @objc private func toggleMenu(_ item: NSMenuItem) { if let key = item.representedObject as? String { toggle(key) } }

    func detach() {
        guard !isDetached else { return }
        isDetached = true
        if let table {
            let range = table.rows(in: table.visibleRect)
            if range.location != NSNotFound { for row in range.location..<range.upperBound {
                if let cell = table.view(atColumn: 0, row: row, makeIfNecessary: false) as? CleanupNameCell {
                    cell.key = nil; cell.check.target = nil; cell.check.action = nil
                }
            } }
        }
        table?.toggleCurrent = nil; table?.contextMenuProvider = nil
        table?.target = nil; table?.doubleAction = nil
        table?.delegate = nil; table?.dataSource = nil; table?.reloadData()
        table = nil; scroll = nil; roots = []; nodes = [:]; previous = []; highlightedKey = nil
        selection = .constant([]); expanded = .constant([]); inspect = { _ in }; showLocations = {}
    }
}
