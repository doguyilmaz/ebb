import AppKit

@MainActor
final class ExploreContentsTableCoordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    private static let reuseIdentifier = NSUserInterfaceItemIdentifier("browse-contents-cell")
    private weak var table: NSTableView?
    private weak var scroll: NativeFileScrollView?
    private var contents: ExploreContentsScroll?
    private var enabled = true
    private var replacingRows = false
    private var titleWidths: [String: CGFloat] = [:]
    private var columnWidth: CGFloat = 0
    private var completedReveal: UUID?

    func mount(_ table: NSTableView, in scroll: NativeFileScrollView) {
        self.table = table
        self.scroll = scroll
        columnWidth = table.tableColumns.first?.width ?? 0
        scroll.didScroll = { [weak self] position in self?.remember(position) }
    }

    func update(_ next: ExploreContentsScroll, enabled: Bool) {
        guard let table, let scroll else { return }
        let previous = contents
        let viewportChanged = !FilePathKey.matches(previous?.reading.path, next.reading.path) ||
            previous?.reading.filter != next.reading.filter || previous?.reading.sort != next.reading.sort
        let rowsChanged = viewportChanged || previous?.rows != next.rows ||
            previous?.reading.emptyMessage != next.reading.emptyMessage
        let presentationChanged = previous?.reading != next.reading || previous?.appearance != next.appearance ||
            self.enabled != enabled
        contents = next
        self.enabled = enabled
        let target = next.reveal.flatMap { request -> Int? in
            guard enabled, completedReveal != request.id else { return nil }
            return next.rows.firstIndex { $0.id == request.item }
        }
        if !rowsChanged, presentationChanged {
            table.enumerateAvailableRowViews { _, index in
                guard let cell = table.view(atColumn: 0, row: index, makeIfNecessary: false) as? ExploreContentsCell else { return }
                self.configure(cell, at: index, with: next)
            }
        }
        if rowsChanged || target != nil {
            replacingRows = true
            let position = viewportChanged ? savedPosition(for: next) : scroll.retainedPosition
            let returnRow = target ?? previous.flatMap { departedBranchRow(from: $0, in: next) }
            if rowsChanged { table.reloadData() }
            scroll.restore(to: position, revealingRow: returnRow, bottomClearance: scroll.contentInsets.bottom)
            if scroll.window != nil {
                scroll.layoutSubtreeIfNeeded()
                let visible = table.rows(in: scroll.documentVisibleRect)
                if visible.length > 0, visible.location != NSNotFound {
                    for index in visible.location..<NSMaxRange(visible) {
                        _ = table.view(atColumn: 0, row: index, makeIfNecessary: true)
                    }
                }
            }
            replacingRows = false
            if let target, let cell = table.view(atColumn: 0, row: target, makeIfNecessary: false) as? ExploreContentsCell,
               cell.focusFromMap() {
                completedReveal = next.reveal?.id
                remember(scroll.retainedPosition)
            }
        }
    }

    private func departedBranchRow(from previous: ExploreContentsScroll, in next: ExploreContentsScroll) -> Int? {
        guard previous.reading.revision == next.reading.revision, previous.reading.emptyMessage != nil,
              let branch = FolderBreadcrumb.branch(containing: previous.reading.path, under: next.reading.path)
        else { return nil }
        return next.rows.firstIndex { $0.path.utf8.elementsEqual(branch.utf8) && $0.node.kind == 0 }
    }

    private func savedPosition(for contents: ExploreContentsScroll) -> CGFloat {
        let reading = contents.reading
        guard reading.filter.isEmpty else { return 0 }
        return contents.store.exploreState.contentsPosition(for: reading.path, sort: reading.sort)
    }

    private func remember(_ position: CGFloat) {
        guard !replacingRows, let contents else { return }
        let reading = contents.reading
        let store = contents.store
        guard reading.filter.isEmpty, FilePathKey.matches(store.browsePath, reading.path), store.resultsRevision == reading.revision,
              store.exploreState.contentsFilter(at: reading.path).isEmpty,
              store.exploreState.folderOrder == reading.sort.order else { return }
        store.exploreState.rememberContentsPosition(position, at: reading.path, sort: reading.sort)
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        guard let contents else { return 0 }
        return contents.rows.isEmpty && contents.reading.emptyMessage != nil ? 1 : contents.rows.count
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool { false }

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        guard let contents, contents.rows.indices.contains(row) else { return 62 }
        return rowHeight(for: contents.rows[row], columnWidth: tableView.tableColumns.first?.width ?? 300)
    }

    private func rowHeight(for entry: ExploreFolderEntry, columnWidth: CGFloat) -> CGFloat {
        let node = entry.node
        let available = ExploreContentsCell.titleWidth(in: columnWidth, showsDisclosure: node.kind == 0 || node.isMapSummary)
        let title = node.mapTitle
        let width: CGFloat
        if let measured = titleWidths[title] {
            width = measured
        } else {
            let label = title as NSString
            // Filenames can contain explicit line breaks as well as soft wraps.
            width = label.rangeOfCharacter(from: .newlines).location == NSNotFound
                ? ceil(label.size(withAttributes: [.font: ExploreContentsCell.titleFont]).width) + 4 : .infinity
            if titleWidths.count == 1024 { titleWidths.removeAll(keepingCapacity: true) }
            titleWidths[title] = width
        }
        return width > available ? 84 : 64
    }

    func tableViewColumnDidResize(_ notification: Notification) {
        guard let table, let width = table.tableColumns.first?.width, width != columnWidth else { return }
        let previousWidth = columnWidth
        columnWidth = width
        guard let contents else { return }
        var changed = IndexSet()
        for (index, entry) in contents.rows.enumerated() {
            if rowHeight(for: entry, columnWidth: previousWidth) != rowHeight(for: entry, columnWidth: width) {
                changed.insert(index)
            }
        }
        guard !changed.isEmpty else { return }
        if !replacingRows { scroll?.preserveTopTableRow() }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0
            table.noteHeightOfRows(withIndexesChanged: changed)
        }
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard let contents else { return nil }
        let id = Self.reuseIdentifier
        let cell = tableView.makeView(withIdentifier: id, owner: self) as? ExploreContentsCell ?? ExploreContentsCell()
        cell.identifier = id
        configure(cell, at: row, with: contents)
        return cell
    }

    private func configure(_ cell: ExploreContentsCell, at index: Int, with contents: ExploreContentsScroll) {
        guard contents.rows.indices.contains(index) else {
            cell.showEmpty(contents.reading.emptyMessage ?? "")
            return
        }
        let entry = contents.rows[index]
        let reading = contents.reading
        cell.configure(entry: entry, appearance: contents.appearance, hover: contents.store.exploreState.mapHover,
                       enabled: enabled, outsideFilter: contents.outsideFilter == entry.id,
                       open: { [weak self] in self?.open(entry, reading: reading) },
                       select: { [weak self] in self?.toggle(entry, reading: reading) ?? false })
    }

    private func current(_ entry: ExploreFolderEntry, reading: ExploreContentsScroll.Reading) -> ExploreContentsScroll? {
        guard enabled, let contents, contents.reading == reading,
              contents.store.canUseBrowseChart(at: reading.path, revision: reading.revision),
              contents.rows.contains(entry) else { return nil }
        return contents
    }

    private func open(_ entry: ExploreFolderEntry, reading: ExploreContentsScroll.Reading) {
        guard let contents = current(entry, reading: reading) else { return }
        if entry.node.isMapSummary {
            Task { [weak self] in
                guard let contents = self?.current(entry, reading: reading) else { return }
                await contents.store.showFolderContents(reading.path)
            }
        } else if entry.node.kind == 0 {
            contents.openFolder(entry.path)
        } else {
            let layout: PathDetailLayout = entry.node.kind == 1 || entry.node.kind == 2 ? .file : .standard
            contents.store.exploreState.detailTarget = PathDetailTarget(path: entry.path, layout: layout)
        }
    }

    private func toggle(_ entry: ExploreFolderEntry, reading: ExploreContentsScroll.Reading) -> Bool {
        guard let contents = current(entry, reading: reading), !entry.node.isMapSummary else { return false }
        let store = contents.store
        if contents.appearance.allowsLiveFileActions || store.selectedPaths.contains(entry.path) {
            store.togglePath(entry.path, isProtected: entry.node.cleanupProtection != nil)
        }
        return store.selectedPaths.contains(entry.path)
    }

    func detach() {
        scroll?.didScroll = nil
        table?.delegate = nil
        table?.dataSource = nil
        contents = nil
    }
}
