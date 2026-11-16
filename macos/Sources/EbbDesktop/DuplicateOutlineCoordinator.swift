import AppKit
import Combine
import EbbCore

@MainActor
final class DuplicateOutlineCoordinator: NSObject, NSOutlineViewDataSource, NSOutlineViewDelegate {
    let choices: DuplicateChoices
    var reveal: (String) -> Void = { _ in }
    weak var table: DuplicateOutlineView?
    weak var scroll: DuplicateOutlineScrollView?
    private var roots: [DuplicateOutlineNode] = []
    private var groups: [DuplicateGroup] = []
    private var root: String?
    var showsGroups = true
    private var presentedGroups = true
    private var keptPaths: [String: String] = [:]
    private var updating = false
    private var choiceObservation: AnyCancellable?

    init(choices: DuplicateChoices) {
        self.choices = choices
        super.init()
        choiceObservation = choices.$kept.sink { [weak self] kept in
            guard let self else { return }
            // @Published emits the incoming value before the property changes.
            // Use that value so AppKit and the review request agree immediately.
            keptPaths = groups.reduce(into: [:]) { paths, group in
                paths[group.id] = group.copyToKeep(preferred: kept[group.id])?.path
            }
            refreshVisibleChoices()
        }
    }

    func update(_ groups: [DuplicateGroup], root: String? = nil) {
        let rootChanged = self.root != root
        self.root = root
        keptPaths = groups.reduce(into: [:]) { paths, group in
            paths[group.id] = group.copyToKeep(preferred: choices.kept[group.id])?.path
        }
        if self.groups != groups || presentedGroups != showsGroups {
            let position = showsGroups ? (self.groups.isEmpty ? choices.scrollPosition : 0) : groups.first.flatMap { choices.comparisonScrollPositions[$0.id] } ?? 0
            updating = true
            self.groups = groups
            presentedGroups = showsGroups
            table?.setAccessibilityLabel(showsGroups ? "Duplicate groups and copies" : "Copies of the selected file")
            table?.setAccessibilityHelp(showsGroups
                ? "Expand a group to compare its files. Select a file and press Space to keep it."
                : "Select a copy to compare it. Press Space to keep the selected copy instead.")
            let nodes = groups.enumerated().map { DuplicateOutlineNode(group: $0.element, index: $0.offset + 1) }
            roots = showsGroups ? nodes : nodes.flatMap(\.children)
            if showsGroups { choices.collapsedGroups.formIntersection(groups.map(\.id)) }
            table?.rowHeight = showsGroups ? 66 : 60
            scroll?.contentInsets.top = showsGroups ? 6 : 0
            scroll?.contentInsets.bottom = showsGroups ? 12 : 6
            scroll?.restorePosition = position
            table?.reloadData()
            for node in roots {
                if case let .group(_, group) = node.content, !choices.collapsedGroups.contains(group.id) { table?.expandItem(node) }
            }
            scroll?.needsLayout = true
            updating = false
        }
        if rootChanged, let table {
            let visible = table.rows(in: table.visibleRect)
            if visible.location != NSNotFound {
                for row in visible.location..<visible.upperBound {
                    guard let node = table.item(atRow: row) as? DuplicateOutlineNode, case let .copy(_, copy) = node.content,
                          let cell = table.view(atColumn: 0, row: row, makeIfNecessary: false) as? DuplicateFileNameCell else { continue }
                    cell.location.stringValue = DuplicateCaptionView.location(copy.path, relativeTo: root)
                }
            }
        }
        refreshVisibleChoices()
    }

    func didScroll(_ y: CGFloat) {
        guard !updating else { return }
        if showsGroups { choices.scrollPosition = y }
        else if let group = groups.first { choices.comparisonScrollPositions[group.id] = y }
    }

    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int { (item as? DuplicateOutlineNode)?.children.count ?? roots.count }
    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any { ((item as? DuplicateOutlineNode)?.children ?? roots)[index] }
    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool { (item as? DuplicateOutlineNode)?.children.isEmpty == false }
    func outlineView(_ outlineView: NSOutlineView, rowViewForItem item: Any) -> NSTableRowView? { NativeFileRowView() }

    func outlineViewSelectionDidChange(_ notification: Notification) {
        guard !updating, let table, let node = table.item(atRow: table.selectedRow) as? DuplicateOutlineNode,
              case let .copy(groupID, copy) = node.content else { return }
        choices.compared[groupID] = copy.path
    }

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        guard let node = item as? DuplicateOutlineNode, let column = tableColumn else { return nil }
        let id = column.identifier
        if id.rawValue == "name" {
            let cell = outlineView.makeView(withIdentifier: id, owner: self) as? DuplicateFileNameCell ?? DuplicateFileNameCell()
            cell.identifier = id
            switch node.content {
            case let .group(index, group):
                cell.name.stringValue = "Group \(index.formatted()) · \(group.copies.count.formatted()) identical copies"
                cell.name.font = .systemFont(ofSize: 15, weight: .semibold)
                cell.location.stringValue = DiskFormat.bytes(group.size) + " each"
                cell.location.setAccessibilityHelp(nil)
                cell.symbol.isHidden = true
                cell.toolTip = cell.name.stringValue + "\n" + cell.location.stringValue
            case let .copy(_, copy):
                let url = URL(fileURLWithPath: copy.path)
                cell.name.stringValue = url.lastPathComponent
                cell.name.font = .systemFont(ofSize: 15, weight: .medium)
                cell.location.stringValue = DuplicateCaptionView.location(copy.path, relativeTo: root)
                cell.location.setAccessibilityHelp(url.deletingLastPathComponent().path)
                cell.symbol.isHidden = false
                cell.symbol.image = NSImage(systemSymbolName: "doc", accessibilityDescription: nil)
                cell.symbol.contentTintColor = .secondaryLabelColor
                cell.toolTip = copy.path
            }
            cell.needsLayout = true
            return cell
        }
        guard case let .copy(_, copy) = node.content else { return nil }
        if id.rawValue == "metadata" {
            let cell = outlineView.makeView(withIdentifier: id, owner: self) as? DuplicateCopyMetadataCell ?? DuplicateCopyMetadataCell()
            cell.identifier = id
            cell.configure(copy)
            return cell
        }
        let cell = outlineView.makeView(withIdentifier: id, owner: self) as? DuplicateActionCell ?? DuplicateActionCell()
        cell.identifier = id
        let button = cell.button
        button.node = node
        button.isBordered = false
        button.font = .systemFont(ofSize: 13)
        button.target = self
        if id.rawValue == "keep" {
            button.imagePosition = .imageLeading
            button.alignment = .left
            button.action = #selector(keepCopy(_:))
            configure(button, node: node)
        } else {
            button.title = ""
            button.imagePosition = .imageOnly
            button.image = NSImage(systemSymbolName: "arrow.up.forward.square", accessibilityDescription: nil)
            button.contentTintColor = .secondaryLabelColor
            button.action = #selector(revealCopy(_:))
            button.toolTip = "Show in Finder"
            button.setAccessibilityLabel("Show \(URL(fileURLWithPath: copy.path).lastPathComponent) in Finder")
        }
        return cell
    }

    func outlineViewItemDidCollapse(_ notification: Notification) {
        guard !updating, let node = notification.userInfo?["NSObject"] as? DuplicateOutlineNode,
              case let .group(_, group) = node.content else { return }
        choices.collapsedGroups.insert(group.id)
    }

    func outlineViewItemDidExpand(_ notification: Notification) {
        guard !updating, let node = notification.userInfo?["NSObject"] as? DuplicateOutlineNode,
              case let .group(_, group) = node.content else { return }
        choices.collapsedGroups.remove(group.id)
    }

    func keep(_ node: DuplicateOutlineNode) {
        guard case let .copy(groupID, copy) = node.content,
              groups.first(where: { $0.id == groupID })?.copies.contains(where: { $0.path == copy.path }) == true else { return }
        if let group = groups.first(where: { $0.id == groupID }) { choices.keep(copy.path, in: group) }
    }

    func keepCurrent() {
        guard let table, let node = table.item(atRow: table.selectedRow) as? DuplicateOutlineNode else { return }
        keep(node)
    }

    func copyCurrent() {
        guard let table, let node = table.item(atRow: table.selectedRow) as? DuplicateOutlineNode else { return }
        copyLocation(node)
    }

    func menu(row: Int) -> NSMenu? {
        guard let node = table?.item(atRow: row) as? DuplicateOutlineNode, case .copy = node.content else { return nil }
        let menu = NSMenu()
        for (title, selector) in [("Keep this copy", #selector(keepMenu(_:))), ("Copy location", #selector(copyMenu(_:))), ("Show in Finder", #selector(revealMenu(_:)))] {
            let item = NSMenuItem(title: title, action: selector, keyEquivalent: "")
            item.target = self
            item.representedObject = node
            menu.addItem(item)
        }
        return menu
    }

    private func configure(_ button: DuplicateFileButton, node: DuplicateOutlineNode) {
        guard case let .copy(groupID, copy) = node.content else { return }
        let kept = keptPaths[groupID] == copy.path
        button.setButtonType(.radio)
        button.state = kept ? .on : .off
        button.title = kept ? "Keep" : "Keep this"
        let indicator = NSImage(systemSymbolName: kept ? "largecircle.fill.circle" : "circle", accessibilityDescription: nil)
        button.image = indicator
        button.alternateImage = indicator
        button.contentTintColor = kept ? EbbTheme.nativePalette[1] : .secondaryLabelColor
        button.setAccessibilityLabel("Keep \(copy.path)")
        button.toolTip = kept ? "This copy stays on your Mac" : "Keep this copy instead"
    }

    private func refreshVisibleChoices() {
        guard let table else { return }
        let keepColumn = table.column(withIdentifier: .init("keep"))
        guard keepColumn >= 0 else { return }
        let visible = table.rows(in: table.visibleRect)
        guard visible.location != NSNotFound else { return }
        for row in visible.location..<visible.upperBound {
            if let cell = table.view(atColumn: keepColumn, row: row, makeIfNecessary: false) as? DuplicateActionCell, let node = cell.button.node { configure(cell.button, node: node) }
        }
    }

    private func copyLocation(_ node: DuplicateOutlineNode) {
        guard case let .copy(_, copy) = node.content else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(copy.path, forType: .string)
    }

    @objc private func keepCopy(_ sender: DuplicateFileButton) { if let node = sender.node { keep(node) } }
    @objc private func revealCopy(_ sender: DuplicateFileButton) {
        if let node = sender.node, case let .copy(_, copy) = node.content { reveal(copy.path) }
    }
    @objc private func keepMenu(_ item: NSMenuItem) { if let node = item.representedObject as? DuplicateOutlineNode { keep(node) } }
    @objc private func copyMenu(_ item: NSMenuItem) { if let node = item.representedObject as? DuplicateOutlineNode { copyLocation(node) } }
    @objc private func revealMenu(_ item: NSMenuItem) {
        if let node = item.representedObject as? DuplicateOutlineNode, case let .copy(_, copy) = node.content { reveal(copy.path) }
    }
}
