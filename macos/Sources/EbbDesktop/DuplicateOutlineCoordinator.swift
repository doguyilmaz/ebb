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
    private var flatOffsets: [(group: Int, copy: Int)]?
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
    private var preferredKeepers: [String: String] = [:]
    private var resolvedKeepers: [Int: String] = [:]
    private var comparisonRow: DuplicateOutlineNode.RowIdentity?
    private var handoffExpansion: String?
    private var updating = false
    private var choiceObservations: Set<AnyCancellable> = []
    private var folderIndex: DuplicateComparisonIndex?

    init(choices: DuplicateChoices) {
        self.choices = choices
        super.init()
        choices.$kept.sink { [weak self] kept in
            guard let self else { return }
            // @Published emits the incoming value before the property changes.
            // Use that value so AppKit and the review request agree immediately.
            preferredKeepers = kept
            resolvedKeepers.removeAll(keepingCapacity: true)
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
        let copyScopeChanged = self.copyListFilter?.scope != copyListFilter?.scope
        // The All copies list keeps the same rows when their review or keeper status changes.
        let copyFilterChanged = copyScopeChanged || (copyListFilter?.scope != .all && self.copyListFilter != copyListFilter)
        self.copyListFilter = copyListFilter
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
        let presentationChanged = presentedRevision == nil || presentedGroups != showsGroups
        let reload = self.groups != groups || presentationChanged || presentedCollapsedDefault != startsCollapsed ||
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
            if self.groups != groups || presentedRevision != choices.resultRevision { folderIndex = nil }
            self.groups = groups
            resolvedKeepers.removeAll(keepingCapacity: true)
            presentedGroups = showsGroups
            presentedCollapsedDefault = startsCollapsed
            presentedRevision = choices.resultRevision
            updateComparisonRow()
            table?.setAccessibilityLabel(showsGroups ? "Duplicate groups and copies" : copyListFilter?.scope.title ?? "Copies of the selected file")
            roots = groups.enumerated().map { DuplicateOutlineNode(group: $0.element, groupOffset: $0.offset) }
            filteredCopyRows = [:]
            flatOffsets = nil
            if !showsGroups, groups.count > 1 || (copyListFilter?.scope ?? .all) != .all {
                var offsets: [(group: Int, copy: Int)] = []
                for (groupOffset, group) in groups.enumerated() {
                    for (index, copy) in group.copies.enumerated() where copyListFilter?.contains(copy.path) != false {
                        if groupOffset == 0, filteredCopyRows[copy.path] == nil { filteredCopyRows[copy.path] = offsets.count }
                        offsets.append((groupOffset, index))
                    }
                }
                flatOffsets = offsets
            }
            if presentationChanged {
                table?.style = showsGroups ? .automatic : .plain
                table?.rowHeight = showsGroups ? 66 : DuplicateFilesOutline.comparisonRowHeight
                scroll?.contentInsets.top = showsGroups ? 6 : 0
                scroll?.contentInsets.bottom = showsGroups ? 12 : DuplicateFilesOutline.comparisonBottomInset
            }
            scroll?.restorePosition = 0
            scroll?.revealRow = nil
            table?.reloadData()
            if showsGroups && (!startsCollapsed || !choices.expandedGroups.isEmpty) {
                for node in roots {
                    if case let .group(group) = node.content, !choices.collapsedGroups.contains(group.id),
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
            var changed = IndexSet()
            table.enumerateAvailableRowViews { _, row in
                guard let node = table.item(atRow: row) as? DuplicateOutlineNode,
                      case let .group(group) = node.content else { return }
                let hit = filterHits[group.id]?.first
                if changedScope.contains(group.id) || previousHits[group.id]?.first != hit || (rootChanged && hit != nil) {
                    changed.insert(row)
                }
            }
            if !changed.isEmpty { table.reloadData(forRowIndexes: changed, columnIndexes: [0]) }
        }
        if rootChanged, let table {
            table.enumerateAvailableRowViews { [self] _, row in
                guard let node = table.item(atRow: row) as? DuplicateOutlineNode, case let .copy(groupID, copy) = node.content,
                      let group = group(at: node.groupOffset, id: groupID),
                      let cell = table.view(atColumn: 0, row: row, makeIfNecessary: false) as? DuplicateCopyRowCell else { return }
                configureLocation(cell.nameCell, path: copy.path, group: group)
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

    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        if let node = item as? DuplicateOutlineNode { return node.childCount }
        if presentedGroups { return roots.count }
        return flatOffsets?.count ?? roots.first?.childCount ?? 0
    }
    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        if let node = item as? DuplicateOutlineNode { return node.child(at: index) }
        if presentedGroups { return roots[index] }
        if let offset = flatOffsets?[index] { return roots[offset.group].child(at: offset.copy) }
        return roots[0].child(at: index)
    }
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
        if !presentedGroups {
            guard case let .copy(groupID, path) = id, let first = groups.first else { return nil }
            if groupID == first.id {
                if flatOffsets != nil { return filteredCopyRows[path] }
                return choices.copyOffset(of: path, in: first)
            }
            return flatOffsets?.firstIndex { groups[$0.group].id == groupID && groups[$0.group].copies[$0.copy].path == path }
        }
        let groupID: String
        switch id {
        case .group(let group), .copy(let group, _): groupID = group
        }
        var parentRow: Int?
        let candidates: ArraySlice<DuplicateOutlineNode>
        if presentedGroups, let index = choices.resultProjection.indexedPositions(in: groups)?[groupID], roots.indices.contains(index) {
            candidates = roots[index...index]
        } else {
            candidates = roots[...]
        }
        for root in candidates where root.rowIdentity == .group(groupID) {
            let row = table.row(forItem: root)
            guard row >= 0 else { continue }
            if root.rowIdentity == id { return row }
            if table.isItemExpanded(root), case let .copy(_, path) = id, case let .group(group) = root.content,
               let offset = choices.copyOffset(of: path, in: group) {
                let child = root.child(at: offset)
                let fileRow = table.row(forItem: child)
                if fileRow >= 0 { return fileRow }
            }
            if parentRow == nil { parentRow = row }
        }
        return parentRow
    }

    private func currentSelection(_ node: DuplicateOutlineNode) -> (DuplicateGroup, DuplicateCopy?)? {
        guard presentedRevision == choices.resultRevision, let table, table.row(forItem: node) >= 0 else { return nil }
        switch node.content {
        case .group(let group): return (group, nil)
        case .copy(let groupID, let copy):
            return group(at: node.groupOffset, id: groupID).map { ($0, copy) }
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
        case let .group(group):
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
            cell.toolTip = "Group \((node.groupOffset + 1).formatted()) · " + cell.name.stringValue + "\n" + cell.location.stringValue
            if let matched { cell.toolTip = (cell.toolTip ?? "") + "\n" + matched }
            cell.needsLayout = true
            return cell
        case let .copy(groupID, copy):
            guard let group = group(at: node.groupOffset, id: groupID) else { return nil }
            let cell = outlineView.makeView(withIdentifier: column.identifier, owner: self) as? DuplicateCopyRowCell ?? DuplicateCopyRowCell()
            cell.identifier = column.identifier
            let url = URL(fileURLWithPath: copy.path)
            let name = cell.nameCell
            name.name.stringValue = url.lastPathComponent
            configureLocation(name, path: copy.path, group: group)
            name.symbol.image = NSImage(systemSymbolName: DuplicateFileCategory.category(path: copy.path).symbol, accessibilityDescription: nil)
            name.symbol.contentTintColor = .secondaryLabelColor
            name.toolTip = copy.path
            cell.toolTip = copy.path
            cell.metadataCell.configure(copy, disposition: disposition(for: copy, in: groupID, offset: node.groupOffset))
            cell.comparisonMarker.isHidden = node.rowIdentity != comparisonRow
            for button in [cell.keepCell.button, cell.reviewCell.button, cell.finderCell.button] {
                button.node = node
                button.target = self
            }
            let keep = cell.keepCell.button
            keep.action = #selector(keepCopy(_:))
            keep.setAccessibilityLabel("Keep \(copy.path)")
            configure(keep, node: node)
            let review = cell.reviewCell.button
            review.action = #selector(includeCopy(_:))
            review.setAccessibilityLabel("Include copy in review: \(copy.path)")
            review.setAccessibilityIdentifier("duplicates.review-copy:" + copy.path)
            configureReview(cell, node: node)
            let finder = cell.finderCell.button
            finder.action = #selector(revealCopy(_:))
            finder.isEnabled = reveal != nil
            finder.setAccessibilityLabel("Show \(url.lastPathComponent) in Finder")
            finder.setAccessibilityHelp(copy.path)
            cell.needsLayout = true
            return cell
        }
    }

    private func configureLocation(_ cell: DuplicateFileNameCell, path: String, group: DuplicateGroup) {
        if folderIndex?.group != group {
            folderIndex = choices.comparisonIndex(for: group)
        }
        cell.configureLocation(folderIndex?.folderCaption(for: path), fallback: DiskFormat.parentLocation(path, relativeTo: root),
                               fullPath: (path as NSString).deletingLastPathComponent)
    }

    func outlineViewItemDidCollapse(_ notification: Notification) {
        guard !updating, let node = notification.userInfo?["NSObject"] as? DuplicateOutlineNode,
              case let .group(group) = node.content else { return }
        choices.collapsedGroups.insert(group.id)
        choices.expandedGroups.remove(group.id)
        if handoffExpansion == group.id { handoffExpansion = nil }
    }

    func outlineViewItemDidExpand(_ notification: Notification) {
        guard !updating, let node = notification.userInfo?["NSObject"] as? DuplicateOutlineNode,
              case let .group(group) = node.content else { return }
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
                item.isEnabled = canChangeKeeper && !needsLocationCheck(at: node.groupOffset, groupID: groupID) && !choices.previewChangedMatches.contains(groupID)
            } else if selector == #selector(revealMenu(_:)) {
                item.isEnabled = reveal != nil
            }
            menu.addItem(item)
        }
        return menu
    }

    private func configure(_ button: DuplicateFileButton, node: DuplicateOutlineNode, changedPreviews: Set<String>? = nil) {
        guard case let .copy(groupID, copy) = node.content else { return }
        let ambiguous = needsLocationCheck(at: node.groupOffset, groupID: groupID)
        let kept = !ambiguous && keeper(at: node.groupOffset, in: groupID) == copy.path
        button.state = kept ? .on : .off
        let title = ambiguous ? "In place" : kept ? "Kept" : "Keep this"
        if button.title != title {
            button.title = title
            let indicator = NSImage(systemSymbolName: kept ? "largecircle.fill.circle" : "circle", accessibilityDescription: nil)
            button.image = indicator
            button.alternateImage = indicator
            button.contentTintColor = kept ? EbbTheme.nativeTide : .secondaryLabelColor
        }
        let needsSearch = (changedPreviews ?? choices.previewChangedMatches).contains(groupID)
        button.isEnabled = canChangeKeeper && !needsSearch && !ambiguous
        let help = ambiguous ? "Open Compare to inspect the recorded paths."
            : needsSearch ? "Search again before changing the keeper."
            : kept ? "This copy stays on your Mac" : "Keep this copy instead"
        if button.toolTip != help { button.toolTip = help }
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
        let state = disposition(for: copy, in: groupID, offset: node.groupOffset)
        let allowed = state != .keeper && state != .skipped
        button.state = state == .proposed ? .on : .off
        button.isEnabled = canChangeCopyReview && allowed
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
        table.enumerateAvailableRowViews { [self] _, row in
            guard let cell = table.view(atColumn: 0, row: row, makeIfNecessary: false) as? DuplicateCopyRowCell,
                  let node = cell.keepCell.button.node, case let .copy(groupID, copy) = node.content else { return }
            configure(cell.keepCell.button, node: node, changedPreviews: changedPreviews)
            cell.finderCell.button.isEnabled = reveal != nil
            configureReview(cell, node: node)
            cell.metadataCell.updateSavings(for: copy, disposition: disposition(for: copy, in: groupID, offset: node.groupOffset))
            cell.comparisonMarker.isHidden = node.rowIdentity != comparisonRow
        }
    }

    private func group(at offset: Int, id: String) -> DuplicateGroup? {
        guard groups.indices.contains(offset), groups[offset].id == id else { return nil }
        return groups[offset]
    }

    private func keeper(at offset: Int, in groupID: String) -> String? {
        guard let group = group(at: offset, id: groupID) else { return nil }
        guard let preferred = preferredKeepers[group.id] else { return group.copies.first?.path }
        if let cached = resolvedKeepers[offset] { return cached }
        let path = group.copyToKeep(preferred: preferred)?.path
        resolvedKeepers[offset] = path
        return path
    }

    private func needsLocationCheck(at offset: Int, groupID: String) -> Bool {
        guard let group = group(at: offset, id: groupID) else { return true }
        return choices.needsLocationCheck(for: group)
    }

    private func disposition(for copy: DuplicateCopy, in groupID: String, offset: Int) -> DuplicateCopyDisposition {
        if needsLocationCheck(at: offset, groupID: groupID) { return .skipped }
        return DuplicateCopyDisposition(isKeeper: keeper(at: offset, in: groupID) == copy.path, leftInPlace: leftCopies[groupID]?.contains(copy.path) == true,
                                 matchSkipped: choices.skippedGroups.contains(groupID))
    }

    private func updateComparisonRow(comparing compared: [String: String]? = nil) {
        let offset = presentedGroups
            ? choices.selectedGroupID.flatMap { choices.resultProjection.position(of: $0, in: groups) }
            : groups.indices.first
        comparisonRow = offset.flatMap { index in
            let group = groups[index]
            return choices.comparison(in: group, keeping: keeper(at: index, in: group.id), comparing: compared, filterHit: filterHits[group.id])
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
