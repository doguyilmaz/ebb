import AppKit
import Combine
import EbbCore

@MainActor
final class DuplicateOutlineCoordinator: NSObject, NSOutlineViewDataSource, NSOutlineViewDelegate {
    let choices: DuplicateChoices
    var reveal: ((String) -> Void)?
    var openComparison: (() -> Bool)?
    weak var table: DuplicateOutlineView?
    weak var scroll: DuplicateOutlineScrollView?
    private var roots: [DuplicateOutlineNode] = []
    private var groups: [DuplicateGroup] = []
    private var root: String?
    private var filterHits: [String: DuplicateFilterHit] = [:]
    private var skippedGroups: Set<String> = []
    private var leftCopies: [String: Set<String>] = [:]
    var supportsCopyReview = false
    var canChangeCopyReview = false
    var canChangeKeeper = true
    var showsGroups = true
    var startsCollapsed = false
    var revealComparisonOnMount = false
    private var presentedGroups = true
    private var presentedCollapsedDefault = false
    private var presentedRevision: Int?
    private var copyListFilter: DuplicateCopyListFilter?
    private var filteredCopyRows: [String: Int] = [:]
    private var keptPaths: [String: String] = [:]
    private var comparisonRow: DuplicateOutlineNode.RowIdentity?
    private var handoffExpansion: String?
    private var updating = false
    private var choiceObservations: Set<AnyCancellable> = []
    private var folderLabels: (groupID: String, byPath: [String: DistinctFileFolders.Caption])?

    init(choices: DuplicateChoices) {
        self.choices = choices
        super.init()
        choices.$kept.sink { [weak self] kept in
            guard let self else { return }
            // @Published emits the incoming value before the property changes.
            // Use that value so AppKit and the review request agree immediately.
            keptPaths = groups.reduce(into: [:]) { paths, group in
                paths[group.id] = group.copyToKeep(preferred: kept[group.id])?.path
            }
            refreshVisibleChoices()
        }.store(in: &choiceObservations)
        choices.$compared.sink { [weak self] compared in
            self?.refreshVisibleChoices(comparing: compared)
        }.store(in: &choiceObservations)
        choices.$leftCopies.sink { [weak self] paths in
            guard let self else { return }
            leftCopies = paths
            refreshVisibleChoices()
        }.store(in: &choiceObservations)
        choices.$previewChangedMatches.dropFirst().sink { [weak self] changed in
            self?.refreshVisibleChoices(changedPreviews: changed)
        }.store(in: &choiceObservations)
    }

    func update(_ groups: [DuplicateGroup], root: String? = nil, filterHits: [String: DuplicateFilterHit] = [:],
                comparisonCardPath: String? = nil, copyListFilter: DuplicateCopyListFilter? = nil) {
        let rootChanged = self.root != root
        let copyFilterChanged = self.copyListFilter != copyListFilter
        let copyScopeChanged = self.copyListFilter?.scope != copyListFilter?.scope
        let sameComparison = !presentedGroups && !showsGroups && self.groups.first?.id == groups.first?.id &&
            presentedRevision == choices.resultRevision
        let previousHits = self.filterHits
        let changedScope = skippedGroups.symmetricDifference(choices.skippedGroups)
        self.root = root
        self.filterHits = filterHits
        skippedGroups = choices.skippedGroups
        let handoff = showsGroups ? choices.takeGroupHandoff().flatMap { transfer in
            transfer.groupID == choices.selectedGroupID && groups.contains { $0.id == transfer.groupID } ? transfer : nil
        } : nil
        let requestedCopy = showsGroups ? nil : choices.takeComparisonReveal(for: groups.first?.id)
        let reload = self.groups != groups || presentedGroups != showsGroups || presentedCollapsedDefault != startsCollapsed ||
            presentedRevision != choices.resultRevision || handoff != nil || copyFilterChanged
        if reload {
            let mountedGroups = presentedGroups && showsGroups && !self.groups.isEmpty
            let keepReading = mountedGroups || (sameComparison && copyListFilter != nil && !copyScopeChanged)
            let anchor = keepReading ? readingAnchor() : nil
            let selection = keepReading ? selectedNode?.rowIdentity : nil
            if !showsGroups || presentedRevision != choices.resultRevision { handoffExpansion = nil }
            if let handoff { handoffExpansion = handoff.copyPath == nil ? nil : handoff.groupID }
            if let handoffExpansion, !groups.contains(where: { $0.id == handoffExpansion }) { self.handoffExpansion = nil }
            updating = true
            if self.groups != groups || presentedRevision != choices.resultRevision { folderLabels = nil }
            self.groups = groups
            self.copyListFilter = copyListFilter
            keptPaths = groups.reduce(into: [:]) { paths, group in
                paths[group.id] = group.copyToKeep(preferred: choices.kept[group.id])?.path
            }
            presentedGroups = showsGroups
            presentedCollapsedDefault = startsCollapsed
            presentedRevision = choices.resultRevision
            updateComparisonRow()
            table?.setAccessibilityLabel(showsGroups ? "Duplicate groups and copies" : copyListFilter?.scope.title ?? "Copies of the selected file")
            if showsGroups {
                filteredCopyRows = [:]
                roots = groups.enumerated().map { DuplicateOutlineNode(group: $0.element, index: $0.offset + 1) }
            } else {
                roots = groups.flatMap { group in
                    group.copies.lazy.filter { copyListFilter?.contains($0.path) != false }.map {
                        DuplicateOutlineNode(copy: $0, groupID: group.id)
                    }
                }
                filteredCopyRows = [:]
                if copyListFilter != nil, let group = groups.first {
                    for (row, node) in roots.enumerated() {
                        guard case let .copy(groupID, copy) = node.content, groupID == group.id else { continue }
                        if filteredCopyRows[copy.path] == nil { filteredCopyRows[copy.path] = row }
                    }
                }
            }
            table?.style = showsGroups ? .automatic : .plain
            table?.rowHeight = showsGroups ? 66 : DuplicateFilesOutline.comparisonRowHeight
            scroll?.contentInsets.top = showsGroups ? 6 : 0
            scroll?.contentInsets.bottom = showsGroups ? 12 : DuplicateFilesOutline.comparisonBottomInset
            scroll?.restorePosition = 0
            scroll?.revealRow = nil
            table?.reloadData()
            if showsGroups && (!startsCollapsed || !choices.expandedGroups.isEmpty) {
                for node in roots {
                    if case let .group(_, group) = node.content, !choices.collapsedGroups.contains(group.id),
                       !startsCollapsed || choices.expandedGroups.contains(group.id) {
                        table?.expandItem(node)
                    }
                }
            }
            if showsGroups {
                // Open the inspection's group in this outline without rewriting its saved disclosure choice.
                if let handoffExpansion, let node = roots.first(where: { $0.rowIdentity == .group(handoffExpansion) }) {
                    table?.expandItem(node)
                }
                let handedOffRow = handoff.flatMap { transfer in
                    transfer.copyPath.flatMap { row(for: .copy(group: transfer.groupID, path: $0)) }
                }
                let groupRow = choices.selectedGroupID.flatMap { row(for: .group($0)) }
                let selectedRow = handoff == nil ? selection.flatMap(row(for:)) ?? groupRow : handedOffRow ?? groupRow
                table?.selectRowIndexes(selectedRow.map { IndexSet(integer: $0) } ?? [], byExtendingSelection: false)
                if let anchor, let row = row(for: anchor.id), let table {
                    scroll?.restorePosition = table.rect(ofRow: row).minY + anchor.offset
                } else if !mountedGroups {
                    scroll?.restorePosition = choices.scrollPosition
                }
                if handoff != nil { scroll?.revealRow = selectedRow }
            } else {
                let scope = copyListFilter?.scope ?? .all
                if copyFilterChanged {
                    let selectedRow = selection.flatMap(row(for:)) ?? comparisonRow.flatMap(row(for:))
                    table?.selectRowIndexes(selectedRow.map { IndexSet(integer: $0) } ?? [], byExtendingSelection: false)
                }
                if let anchor, let row = row(for: anchor.id), let table {
                    scroll?.restorePosition = table.rect(ofRow: row).minY + anchor.offset
                } else {
                    scroll?.restorePosition = groups.first.flatMap { choices.comparisonScrollPositions[$0.id]?[scope] } ?? 0
                }
            }
            scroll?.needsLayout = true
            updating = false
        } else if showsGroups, previousHits != filterHits || rootChanged || !changedScope.isEmpty, let table {
            let visible = table.rows(in: table.visibleRect)
            if visible.location != NSNotFound {
                let changed = IndexSet((visible.location..<visible.upperBound).filter { row in
                    guard let node = table.item(atRow: row) as? DuplicateOutlineNode,
                          case let .group(_, group) = node.content else { return false }
                    let hit = filterHits[group.id]?.first
                    return changedScope.contains(group.id) || previousHits[group.id]?.first != hit || (rootChanged && hit != nil)
                })
                if !changed.isEmpty { table.reloadData(forRowIndexes: changed, columnIndexes: [0]) }
            }
        }
        if rootChanged, let table {
            let visible = table.rows(in: table.visibleRect)
            if visible.location != NSNotFound {
                for row in visible.location..<visible.upperBound {
                    guard let node = table.item(atRow: row) as? DuplicateOutlineNode, case let .copy(groupID, copy) = node.content,
                          let cell = table.view(atColumn: 0, row: row, makeIfNecessary: false) as? DuplicateCopyRowCell else { continue }
                    configureLocation(cell.nameCell, path: copy.path, groupID: groupID)
                }
            }
        }
        let readingHelp = showsGroups ? "Expand a group to see its files. Return opens the selected match in Compare."
            : "Select a copy to compare it."
        let keepHelp = showsGroups ? " Space keeps the selected copy." : " Press Space to keep the selected copy instead."
        let help = canChangeKeeper ? readingHelp + keepHelp : readingHelp
        if table?.accessibilityHelp() != help { table?.setAccessibilityHelp(help) }
        refreshVisibleChoices()
        if !showsGroups, requestedCopy != nil || (reload && revealComparisonOnMount && !sameComparison) {
            revealComparedRow(requestedCopy, cardPath: comparisonCardPath)
        }
    }

    private func revealComparedRow(_ requestedCopy: String?, cardPath: String?) {
        guard let table, let scroll, let identity = comparisonRow, case let .copy(_, path) = identity,
              requestedCopy == nil || requestedCopy == path, cardPath == nil || cardPath == path else { return }
        let row = row(for: identity)
        updating = true
        table.selectRowIndexes(row.map { IndexSet(integer: $0) } ?? [], byExtendingSelection: false)
        updating = false
        scroll.revealRow = row
        scroll.needsLayout = true
    }

    func didScroll(_ y: CGFloat) {
        guard !updating else { return }
        if showsGroups { choices.scrollPosition = y }
        else if let group = groups.first {
            choices.comparisonScrollPositions[group.id, default: [:]][copyListFilter?.scope ?? .all] = y
        }
    }

    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int { (item as? DuplicateOutlineNode)?.childCount ?? roots.count }
    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any { ((item as? DuplicateOutlineNode)?.children ?? roots)[index] }
    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool { ((item as? DuplicateOutlineNode)?.childCount ?? 0) > 0 }
    func outlineView(_ outlineView: NSOutlineView, rowViewForItem item: Any) -> NSTableRowView? { NativeFileRowView() }

    func outlineViewSelectionDidChange(_ notification: Notification) {
        guard !updating, let node = selectedNode, let (group, copy) = currentSelection(node) else { return }
        choices.focus(group, copy: copy?.path)
        if presentedGroups { refreshVisibleChoices(comparing: choices.compared) }
    }

    private var selectedNode: DuplicateOutlineNode? {
        guard let table, table.selectedRow >= 0 else { return nil }
        return table.item(atRow: table.selectedRow) as? DuplicateOutlineNode
    }

    private func readingAnchor() -> (id: DuplicateOutlineNode.RowIdentity, offset: CGFloat)? {
        guard let table else { return nil }
        let y = table.visibleRect.minY
        let row = table.row(at: NSPoint(x: table.bounds.midX, y: y))
        guard row >= 0, let node = table.item(atRow: row) as? DuplicateOutlineNode else { return nil }
        return (node.rowIdentity, y - table.rect(ofRow: row).minY)
    }

    private func row(for id: DuplicateOutlineNode.RowIdentity) -> Int? {
        guard let table else { return nil }
        if !presentedGroups, case let .copy(groupID, path) = id, let group = groups.first, group.id == groupID {
            if copyListFilter != nil { return filteredCopyRows[path] }
            return choices.copyOffset(of: path, in: group)
        }
        let groupID: String
        switch id {
        case .group(let group), .copy(let group, _): groupID = group
        }
        var parentRow: Int?
        for root in roots where root.rowIdentity == .group(groupID) {
            let row = table.row(forItem: root)
            guard row >= 0 else { continue }
            if root.rowIdentity == id { return row }
            if table.isItemExpanded(root), let file = root.children.first(where: { $0.rowIdentity == id }) {
                let fileRow = table.row(forItem: file)
                if fileRow >= 0 { return fileRow }
            }
            if parentRow == nil { parentRow = row }
        }
        return parentRow
    }

    private func currentSelection(_ node: DuplicateOutlineNode) -> (DuplicateGroup, DuplicateCopy?)? {
        guard presentedRevision == choices.resultRevision, let table, table.row(forItem: node) >= 0 else { return nil }
        switch node.content {
        case .group(_, let group): return (group, nil)
        case .copy(let groupID, let copy):
            return groups.first { $0.id == groupID }.map { ($0, copy) }
        }
    }

    func compareCurrent() -> Bool {
        guard presentedGroups, let openComparison, let node = selectedNode,
              let revision = presentedRevision,
              let (group, copy) = currentSelection(node), openComparison() else { return false }
        choices.focus(group, copy: copy?.path)
        choices.requestComparisonReveal(in: group, revision: revision, filterHit: filterHits[group.id])
        return true
    }

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        guard let node = item as? DuplicateOutlineNode, let column = tableColumn else { return nil }
        switch node.content {
        case let .group(index, group):
            let id = NSUserInterfaceItemIdentifier("group")
            let cell = outlineView.makeView(withIdentifier: id, owner: self) as? DuplicateFileNameCell ?? DuplicateFileNameCell()
            cell.identifier = id
            let matched = filterHits[group.id]?.first
            let path = matched ?? group.copies.first?.path
            cell.name.stringValue = path.map { ($0 as NSString).lastPathComponent } ?? "Matching files"
            cell.name.font = .systemFont(ofSize: 15, weight: .semibold)
            cell.location.stringValue = "\(group.copies.count.formatted()) identical copies · \(DiskFormat.bytes(group.size)) each"
            if let matched, let root { cell.location.stringValue += " · " + DiskFormat.parentLocation(matched, relativeTo: root) }
            if skippedGroups.contains(group.id) { cell.location.stringValue = "Skipped · " + cell.location.stringValue }
            cell.location.setAccessibilityHelp(matched)
            cell.symbol.isHidden = true
            cell.toolTip = "Group \(index.formatted()) · " + cell.name.stringValue + "\n" + cell.location.stringValue
            if let matched { cell.toolTip = (cell.toolTip ?? "") + "\n" + matched }
            cell.needsLayout = true
            return cell
        case let .copy(groupID, copy):
            let cell = outlineView.makeView(withIdentifier: column.identifier, owner: self) as? DuplicateCopyRowCell ?? DuplicateCopyRowCell()
            cell.identifier = column.identifier
            let url = URL(fileURLWithPath: copy.path)
            let name = cell.nameCell
            name.name.stringValue = url.lastPathComponent
            configureLocation(name, path: copy.path, groupID: groupID)
            name.symbol.image = NSImage(systemSymbolName: DuplicateFileCategory.category(path: copy.path).symbol, accessibilityDescription: nil)
            name.symbol.contentTintColor = .secondaryLabelColor
            name.toolTip = copy.path
            cell.toolTip = copy.path
            cell.metadataCell.configure(copy, disposition: disposition(for: copy, in: groupID))
            cell.comparisonMarker.isHidden = node.rowIdentity != comparisonRow
            for button in [cell.keepCell.button, cell.finderCell.button] {
                button.node = node
                button.isBordered = false
                button.font = .systemFont(ofSize: 13)
                button.target = self
            }
            let keep = cell.keepCell.button
            keep.imagePosition = .imageLeading
            keep.alignment = .left
            keep.action = #selector(keepCopy(_:))
            configure(keep, node: node)
            configureReview(cell, node: node)
            let finder = cell.finderCell.button
            finder.title = ""
            finder.imagePosition = .imageOnly
            finder.image = NSImage(systemSymbolName: "arrow.up.forward.square", accessibilityDescription: nil)
            finder.contentTintColor = .secondaryLabelColor
            finder.action = #selector(revealCopy(_:))
            finder.isEnabled = reveal != nil
            finder.toolTip = "Show in Finder"
            finder.setAccessibilityLabel("Show \(url.lastPathComponent) in Finder")
            finder.setAccessibilityHelp(copy.path)
            cell.needsLayout = true
            return cell
        }
    }

    private func configureLocation(_ cell: DuplicateFileNameCell, path: String, groupID: String) {
        if folderLabels?.groupID != groupID {
            let paths = groups.first { $0.id == groupID }?.copies.map(\.path) ?? []
            let labels = zip(paths, DistinctFileFolders.captions(for: paths))
            folderLabels = (groupID, Dictionary(labels, uniquingKeysWith: { first, _ in first }))
        }
        cell.configureLocation(folderLabels?.byPath[path], fallback: DiskFormat.parentLocation(path, relativeTo: root),
                               fullPath: (path as NSString).deletingLastPathComponent)
    }

    func outlineViewItemDidCollapse(_ notification: Notification) {
        guard !updating, let node = notification.userInfo?["NSObject"] as? DuplicateOutlineNode,
              case let .group(_, group) = node.content else { return }
        choices.collapsedGroups.insert(group.id)
        choices.expandedGroups.remove(group.id)
        if handoffExpansion == group.id { handoffExpansion = nil }
    }

    func outlineViewItemDidExpand(_ notification: Notification) {
        guard !updating, let node = notification.userInfo?["NSObject"] as? DuplicateOutlineNode,
              case let .group(_, group) = node.content else { return }
        choices.collapsedGroups.remove(group.id)
        choices.expandedGroups.insert(group.id)
    }

    func keep(_ node: DuplicateOutlineNode) {
        guard canChangeKeeper, let (group, copy) = currentSelection(node), let copy else { return }
        choices.keep(copy.path, in: group, filterHit: filterHits[group.id])
    }

    func keepCurrent() {
        guard let node = selectedNode else { return }
        keep(node)
    }

    func copyCurrent() {
        guard let node = selectedNode else { return }
        copyLocation(node)
    }

    func menu(row: Int) -> NSMenu? {
        guard let node = table?.item(atRow: row) as? DuplicateOutlineNode, case .copy(let groupID, _) = node.content else { return nil }
        let menu = NSMenu()
        menu.autoenablesItems = false
        for (title, selector) in [("Keep this copy", #selector(keepMenu(_:))), ("Copy location", #selector(copyMenu(_:))), ("Show in Finder", #selector(revealMenu(_:)))] {
            let item = NSMenuItem(title: title, action: selector, keyEquivalent: "")
            item.target = self
            item.representedObject = node
            if selector == #selector(keepMenu(_:)) {
                item.isEnabled = canChangeKeeper && !choices.previewChangedMatches.contains(groupID)
            } else if selector == #selector(revealMenu(_:)) {
                item.isEnabled = reveal != nil
            }
            menu.addItem(item)
        }
        return menu
    }

    private func configure(_ button: DuplicateFileButton, node: DuplicateOutlineNode, changedPreviews: Set<String>? = nil) {
        guard case let .copy(groupID, copy) = node.content else { return }
        let kept = keptPaths[groupID] == copy.path
        button.setButtonType(.radio)
        button.state = kept ? .on : .off
        button.title = kept ? "Kept" : "Keep this"
        let needsSearch = (changedPreviews ?? choices.previewChangedMatches).contains(groupID)
        button.isEnabled = canChangeKeeper && !needsSearch
        let indicator = NSImage(systemSymbolName: kept ? "largecircle.fill.circle" : "circle", accessibilityDescription: nil)
        button.image = indicator
        button.alternateImage = indicator
        button.contentTintColor = kept ? EbbTheme.nativeTide : .secondaryLabelColor
        button.setAccessibilityLabel("Keep \(copy.path)")
        button.toolTip = needsSearch ? "Search again before changing the keeper."
            : kept ? "This copy stays on your Mac" : "Keep this copy instead"
    }

    private func configureReview(_ cell: DuplicateCopyRowCell, node: DuplicateOutlineNode) {
        guard case let .copy(groupID, copy) = node.content else { return }
        let hidden = !supportsCopyReview
        if cell.reviewCell.isHidden != hidden {
            cell.reviewCell.isHidden = hidden
            cell.needsLayout = true
        }
        guard !hidden else { return }
        let button = cell.reviewCell.button
        button.node = node
        button.target = self
        button.action = #selector(includeCopy(_:))
        button.setButtonType(.switch)
        button.font = .systemFont(ofSize: 12)
        button.title = "Review"
        let state = disposition(for: copy, in: groupID)
        let allowed = state != .keeper && state != .skipped
        button.state = state == .proposed ? .on : .off
        button.isEnabled = canChangeCopyReview && allowed
        button.setAccessibilityLabel("Include copy in review: \(copy.path)")
        button.setAccessibilityIdentifier("duplicates.review-copy:" + copy.path)
        button.toolTip = "Clear to leave this copy in place."
    }

    private func refreshVisibleChoices(comparing compared: [String: String]? = nil, changedPreviews: Set<String>? = nil) {
        let previousComparison = comparisonRow
        updateComparisonRow(comparing: compared)
        guard let table else { return }
        if previousComparison != comparisonRow {
            // AppKit may retain either row while it is outside the viewport.
            for identity in [previousComparison, comparisonRow].compactMap({ $0 }) {
                guard let row = row(for: identity),
                      let cell = table.view(atColumn: 0, row: row, makeIfNecessary: false) as? DuplicateCopyRowCell else { continue }
                cell.comparisonMarker.isHidden = identity != comparisonRow
            }
        }
        guard compared == nil else { return }
        let visible = table.rows(in: table.visibleRect)
        guard visible.location != NSNotFound else { return }
        for row in visible.location..<visible.upperBound {
            guard let cell = table.view(atColumn: 0, row: row, makeIfNecessary: false) as? DuplicateCopyRowCell,
                  let node = cell.keepCell.button.node, case let .copy(groupID, copy) = node.content else { continue }
            configure(cell.keepCell.button, node: node, changedPreviews: changedPreviews)
            cell.finderCell.button.isEnabled = reveal != nil
            configureReview(cell, node: node)
            cell.metadataCell.updateSavings(for: copy, disposition: disposition(for: copy, in: groupID))
            cell.comparisonMarker.isHidden = node.rowIdentity != comparisonRow
        }
    }

    private func disposition(for copy: DuplicateCopy, in groupID: String) -> DuplicateCopyDisposition {
        DuplicateCopyDisposition(isKeeper: keptPaths[groupID] == copy.path, leftInPlace: leftCopies[groupID]?.contains(copy.path) == true,
                                 matchSkipped: choices.skippedGroups.contains(groupID))
    }

    private func updateComparisonRow(comparing compared: [String: String]? = nil) {
        let group = presentedGroups ? groups.first { $0.id == choices.selectedGroupID } : groups.first
        comparisonRow = group.flatMap { group in
            choices.comparison(in: group, keeping: keptPaths[group.id], comparing: compared, filterHit: filterHits[group.id])
                .map { .copy(group: group.id, path: $0.path) }
        }
    }

    private func copyLocation(_ node: DuplicateOutlineNode) {
        guard let (_, copy) = currentSelection(node), let copy else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(copy.path, forType: .string)
    }

    @objc private func keepCopy(_ sender: DuplicateFileButton) { if let node = sender.node { keep(node) } }
    @objc private func includeCopy(_ sender: DuplicateFileButton) {
        guard supportsCopyReview, canChangeCopyReview, let node = sender.node,
              let (group, copy) = currentSelection(node), let copy, let revision = presentedRevision else { return }
        choices.includeCopy(sender.state == .on, path: copy.path, in: group, revision: revision)
    }
    @objc private func revealCopy(_ sender: DuplicateFileButton) {
        if let node = sender.node, let (_, copy) = currentSelection(node), let copy { reveal?(copy.path) }
    }
    @objc private func keepMenu(_ item: NSMenuItem) { if let node = item.representedObject as? DuplicateOutlineNode { keep(node) } }
    @objc private func copyMenu(_ item: NSMenuItem) { if let node = item.representedObject as? DuplicateOutlineNode { copyLocation(node) } }
    @objc private func revealMenu(_ item: NSMenuItem) {
        if let node = item.representedObject as? DuplicateOutlineNode, let (_, copy) = currentSelection(node), let copy { reveal?(copy.path) }
    }
}
