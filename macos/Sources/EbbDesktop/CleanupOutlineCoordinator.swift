import AppKit
import EbbCore
import SwiftUI

@MainActor
final class CleanupOutlineCoordinator: NSObject, NSOutlineViewDataSource, NSOutlineViewDelegate {
    var selection: Binding<Set<String>>
    var expanded: Binding<Set<String>>
    var inspect: (String) -> Void = { _ in }
    var showLocations: () -> Void = {}
    var canChangeSelection: () -> Bool = { true }
    var sourceUnavailable = false
    weak var table: CleanupOutlineView?
    weak var scroll: NativeFileScrollView?
    private var previous: [[EbbCore.FindingView]] = []
    private var roots: [CleanupOutlineNode] = []
    private var nodes: [String: CleanupOutlineNode] = [:]
    private var updating = false
    private var highlightedKey: String?
    private var reviewScope = CleanupReviewScope()
    private var filteredPosition: CGFloat = 0
    private var positionsBeforeOutcome: [Bool: CGFloat] = [:]
    private var menuRevision = 0
    private var wasInteractive = true
    private(set) var isDetached = false

    init(selection: Binding<Set<String>>, expanded: Binding<Set<String>>) { self.selection = selection; self.expanded = expanded }

    func update(_ groups: [CleanupGroup], highlightedKey: String?, scope: CleanupReviewScope = .init()) {
        guard !isDetached, let table else { return }
        updating = true
        defer { updating = false }
        self.highlightedKey = highlightedKey
        let input = groups.map(\.findings)
        let showsSelection = scope.selectedIDs != nil
        let wasShowingSelection = reviewScope.selectedIDs != nil
        let changedMode = wasShowingSelection != showsSelection
        let changedOutcome = reviewScope.outcome != scope.outcome
        let isFlat = showsSelection || scope.outcome != nil || scope.locationQuery != nil
        let wasFlat = wasShowingSelection || reviewScope.outcome != nil || reviewScope.locationQuery != nil
        let changed = previous != input || isFlat != wasFlat || changedMode
        let interactive = canChangeSelection()
        if changed || reviewScope != scope || wasInteractive != interactive { menuRevision += 1 }
        wasInteractive = interactive
        var offset = scroll?.retainedPosition ?? 0
        if changedMode {
            if showsSelection {
                filteredPosition = offset
                positionsBeforeOutcome[true] = nil
                offset = 0
            } else {
                offset = filteredPosition
            }
        } else if changedOutcome {
            if scope.outcome == nil {
                offset = positionsBeforeOutcome.removeValue(forKey: showsSelection) ?? offset
            } else {
                if reviewScope.outcome == nil { positionsBeforeOutcome[showsSelection] = offset }
                offset = 0
            }
        }
        reviewScope = scope
        if changed {
            previous = input
            roots = isFlat ? input.flatMap { $0.map(CleanupOutlineNode.init(finding:)) } :
                groups.map(CleanupOutlineNode.init(group:))
            nodes = [:]
            for root in roots { nodes[root.key] = root }
            table.reloadData()
        }
        for root in roots where root.childCount > 0 {
            let wanted = expanded.wrappedValue.contains(root.category)
            if wanted != table.isItemExpanded(root) {
                if wanted { table.expandItem(root) } else { table.collapseItem(root) }
            }
        }
        if let highlightedKey, let node = nodes[highlightedKey], table.row(forItem: node) >= 0 {
            let row = table.row(forItem: node)
            if table.selectedRow != row { table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false) }
        } else { table.deselectAll(nil) }
        if changed || changedMode || changedOutcome { scroll?.restore(to: offset) }
        refreshChecks()
    }

    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int { (item as? CleanupOutlineNode)?.childCount ?? roots.count }
    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        guard let parent = item as? CleanupOutlineNode else { return roots[index] }
        if let children = parent.children { return children[index] }
        let children = parent.loadChildren()
        for child in children { nodes[child.key] = child }
        return children[index]
    }
    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool { ((item as? CleanupOutlineNode)?.childCount ?? 0) > 0 }
    func outlineView(_ outlineView: NSOutlineView, rowViewForItem item: Any) -> NSTableRowView? { NativeFileRowView() }

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        guard let node = item as? CleanupOutlineNode, let id = tableColumn?.identifier else { return nil }
        if id.rawValue == "name" {
            let cell = outlineView.makeView(withIdentifier: id, owner: self) as? CleanupNameCell ?? CleanupNameCell()
            cell.identifier = id; cell.key = node.key
            cell.name.stringValue = node.title
            cell.name.textColor = .labelColor
            let category = node.childCount > 0
            cell.name.font = .systemFont(ofSize: category ? 15 : 14, weight: category ? .semibold : .medium)
            let checked = reviewScope.selectedIDs != nil
            let subtitle = node.subtitle(checked: checked)
            cell.updateSubtitle(subtitle)
            let symbol = category ? EbbCategory.symbol(node.category) : node.isKept ? CleanupProtection.symbol : nil
            cell.symbol.isHidden = symbol == nil
            cell.symbol.image = symbol.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }
            cell.symbol.contentTintColor = node.isKept ? .secondaryLabelColor : EbbTheme.nativeTide
            cell.toolTip = node.title + "\n" + (checked ? node.subtitle().text : subtitle.text)
            configure(cell.check, node: node)
            cell.check.target = self; cell.check.action = #selector(toggleCheck(_:))
            return cell
        }
        let cell = outlineView.makeView(withIdentifier: id, owner: self) as? NativeFileValueCell ?? NativeFileValueCell()
        cell.identifier = id
        cell.value.stringValue = DiskFormat.bytes(reviewScope.selectedIDs == nil ? node.bytes : node.reviewBytes)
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
        if !value { menuRevision += 1 }
        if value { expanded.wrappedValue.insert(node.category) } else { expanded.wrappedValue.remove(node.category) }
        if !value, let highlightedKey, let child = nodes[highlightedKey], child.childCount == 0, child.category == node.category {
            self.highlightedKey = node.key
            if let table { table.selectRowIndexes(IndexSet(integer: table.row(forItem: node)), byExtendingSelection: false) }
            inspect(node.key)
        }
    }

    private func configure(_ button: NSButton, node: CleanupOutlineNode) {
        let selected = node.eligibleIDs.intersection(selection.wrappedValue)
        let interactive = canChangeSelection()
        button.isHidden = node.isKept
        button.isEnabled = !node.eligibleIDs.isEmpty && interactive
        button.state = selected.isEmpty ? .off : selected == node.eligibleIDs ? .on : .mixed
        button.setAccessibilityLabel("Select \(node.title) for review")
        let help = node.eligibleIDs.isEmpty ? "This row contains items kept out of cleanup or guidance." :
            interactive ? (reviewScope.locationQuery == nil ? nil : "Checks the whole item, including its other reviewable locations.") : sourceUnavailable ? "Live review is paused until the scan location is available." :
                "Load the current cleanup list before changing selections."
        button.setAccessibilityHelp(help)
        button.toolTip = help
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
        guard !isDetached, canChangeSelection(), let node = nodes[key], !node.eligibleIDs.isEmpty else { return }
        changeSelection(node.eligibleIDs, keep: node.eligibleIDs.isSubset(of: selection.wrappedValue))
    }
    func toggleCurrent() { if let table, let key = (table.item(atRow: table.selectedRow) as? CleanupOutlineNode)?.key { toggle(key) } }
    @objc private func toggleCheck(_ sender: NSButton) { if let key = (sender.superview as? CleanupNameCell)?.key { toggle(key) } }
    @objc func openLocations(_ sender: Any?) {
        guard !isDetached, let table, let node = table.item(atRow: table.selectedRow) as? CleanupOutlineNode else { return }
        if case .finding = node.content { showLocations() }
        else if node.childCount == 1 { showLocations() }
        else if table.isItemExpanded(node) { table.collapseItem(node) } else { table.expandItem(node) }
    }
    func menu(row: Int) -> NSMenu? {
        guard !isDetached, canChangeSelection(), let node = table?.item(atRow: row) as? CleanupOutlineNode, !node.eligibleIDs.isEmpty else { return nil }
        let keep = node.eligibleIDs.isSubset(of: selection.wrappedValue)
        let menu = NSMenu()
        let item = NSMenuItem(title: keep ? "Keep these items" : "Select for review", action: #selector(applyMenu(_:)), keyEquivalent: "")
        item.representedObject = MenuCommand(revision: menuRevision, key: node.key, keep: keep)
        item.target = self
        menu.addItem(item)
        return menu
    }

    private struct MenuCommand {
        let revision: Int
        let key: String
        let keep: Bool
    }

    @objc private func applyMenu(_ item: NSMenuItem) {
        guard !isDetached, canChangeSelection(), let command = item.representedObject as? MenuCommand,
              command.revision == menuRevision, let node = nodes[command.key],
              let table, table.row(forItem: node) >= 0 else { return }
        changeSelection(node.eligibleIDs, keep: command.keep)
    }

    private func changeSelection(_ ids: Set<String>, keep: Bool) {
        let previous = selection.wrappedValue
        let next = keep ? previous.subtracting(ids) : previous.union(ids)
        guard next != previous else { return }
        selection.wrappedValue = next
        refreshChecks()
    }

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
        canChangeSelection = { false }
    }
}
