import AppKit
import EbbCore

@MainActor
final class DuplicateMatchListCoordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    let choices: DuplicateChoices
    weak var table: NSTableView?
    private var groups: [DuplicateGroup] = []
    private var filterHits: [String: DuplicateFilterHit] = [:]
    private var root: String?
    private var keeps: [String: String] = [:]
    private var skippedGroups: Set<String> = []
    private var leftCopies: [String: Set<String>] = [:]
    private var updating = false
    init(choices: DuplicateChoices) { self.choices = choices }
    func update(_ groups: [DuplicateGroup], filterHits: [String: DuplicateFilterHit] = [:], root: String? = nil) {
        guard let table else { return }
        updating = true
        defer { updating = false }
        let revealSelectedMatch = self.groups.isEmpty && choices.selectedGroupID != nil
        let rootChanged = self.root != root
        let skipped = choices.skippedGroups
        let leaving = choices.leftCopies
        self.root = root
        if self.groups != groups {
            let top = table.row(at: NSPoint(x: 1, y: table.visibleRect.minY))
            let anchor = self.groups.indices.contains(top) ? self.groups[top].id : nil
            let offset = top >= 0 ? table.visibleRect.minY - table.rect(ofRow: top).minY : 0
            self.groups = groups
            self.filterHits = filterHits
            keeps = choices.kept
            skippedGroups = skipped
            leftCopies = leaving
            table.reloadData()
            if let anchor, let index = groups.firstIndex(where: { $0.id == anchor }) {
                table.scroll(NSPoint(x: 0, y: table.rect(ofRow: index).minY + offset))
            } else { table.scroll(.zero) }
        } else if keeps != choices.kept || self.filterHits != filterHits || skippedGroups != skipped || leftCopies != leaving || rootChanged {
            let updated = choices.kept
            func needsReload(_ group: DuplicateGroup) -> Bool {
                let hit = filterHits[group.id]?.first
                if self.filterHits[group.id]?.first != hit || (rootChanged && hit != nil) { return true }
                if skippedGroups.contains(group.id) != skipped.contains(group.id) { return true }
                let previous = keeps[group.id], current = updated[group.id]
                let priorCopies = leftCopies[group.id] ?? [], newCopies = leaving[group.id] ?? []
                guard previous != current || priorCopies != newCopies else { return false }
                return group.extraBytes(keeping: previous, leaving: priorCopies)
                    != group.extraBytes(keeping: current, leaving: newCopies)
            }
            // Include AppKit's prefetched views. Other rows read the latest choices when materialized.
            var changedRows = IndexSet()
            table.enumerateAvailableRowViews { _, index in
                if groups.indices.contains(index), needsReload(groups[index]) { changedRows.insert(index) }
            }
            keeps = updated
            skippedGroups = skipped
            leftCopies = leaving
            self.filterHits = filterHits
            if !changedRows.isEmpty {
                table.reloadData(forRowIndexes: changedRows, columnIndexes: IndexSet(integer: 0))
            }
        }
        let selected = choices.visibleMatchIndex(in: groups)
        let indexes = selected.map { IndexSet(integer: $0) } ?? IndexSet()
        if table.selectedRowIndexes != indexes { table.selectRowIndexes(indexes, byExtendingSelection: false) }
        if revealSelectedMatch, let selected { table.scrollRowToVisible(selected) }
    }
    func numberOfRows(in tableView: NSTableView) -> Int { groups.count }
    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? { NativeFileRowView() }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard groups.indices.contains(row) else { return nil }
        let group = groups[row], id = NSUserInterfaceItemIdentifier("match")
        let cell = tableView.makeView(withIdentifier: id, owner: self) as? DuplicateMatchCell ?? DuplicateMatchCell()
        cell.identifier = id
        let filterPath = filterHits[group.id]?.first
        let path = filterPath ?? group.copies.first?.path ?? ""
        let url = URL(fileURLWithPath: path)
        let name = url.lastPathComponent
        cell.name.stringValue = name.isEmpty ? "Matching files" : name
        let parent = url.deletingLastPathComponent()
        if filterPath != nil, let root {
            cell.folder.stringValue = DiskFormat.parentLocation(path, relativeTo: root)
        } else {
            cell.folder.stringValue = parent.lastPathComponent.isEmpty ? parent.path : parent.lastPathComponent
        }
        let extra = group.extraBytes(keeping: keeps[group.id], leaving: leftCopies[group.id] ?? [])
        let status = skippedGroups.contains(group.id) ? "Skipped" : choices.needsLocationCheck(for: group) ? "Check locations" : "\(DiskFormat.bytes(extra)) extra"
        cell.summary.stringValue = "\(group.copies.count.formatted()) copies · \(status)"
        let category = DuplicateFileCategory.category(path: path)
        cell.symbol.image = NSImage(systemSymbolName: category.symbol, accessibilityDescription: nil)
        cell.symbol.contentTintColor = EbbTheme.nativeTide
        cell.toolTip = cell.name.stringValue + "\n" + "\(DiskFormat.bytes(group.size)) each · " + cell.summary.stringValue + "\n" + path
        return cell
    }
    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !updating, let row = table?.selectedRow, groups.indices.contains(row) else { return }
        choices.selectedGroupID = groups[row].id
    }
}
