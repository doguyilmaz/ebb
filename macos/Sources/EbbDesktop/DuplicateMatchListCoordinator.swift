import AppKit
import EbbCore

@MainActor
final class DuplicateMatchListCoordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    let choices: DuplicateChoices
    weak var table: NSTableView?
    private var groups: [DuplicateGroup] = []
    private var keeps: [String: String] = [:]
    private var updating = false
    init(choices: DuplicateChoices) { self.choices = choices }
    func update(_ groups: [DuplicateGroup]) {
        guard let table else { return }
        updating = true
        defer { updating = false }
        let revealSelectedMatch = self.groups.isEmpty && choices.selectedGroupID != nil
        if self.groups != groups {
            let top = table.row(at: NSPoint(x: 1, y: table.visibleRect.minY))
            let anchor = self.groups.indices.contains(top) ? self.groups[top].id : nil
            let offset = top >= 0 ? table.visibleRect.minY - table.rect(ofRow: top).minY : 0
            self.groups = groups; keeps = choices.kept; table.reloadData()
            if let anchor, let index = groups.firstIndex(where: { $0.id == anchor }) {
                table.scroll(NSPoint(x: 0, y: table.rect(ofRow: index).minY + offset))
            } else { table.scroll(.zero) }
        } else if keeps != choices.kept {
            let updated = choices.kept
            let changedRows = IndexSet(groups.indices.filter { index in
                let group = groups[index]
                let previous = keeps[group.id], current = updated[group.id]
                return previous != current && group.extraBytes(keeping: previous) != group.extraBytes(keeping: current)
            })
            keeps = updated
            if !changedRows.isEmpty {
                table.reloadData(forRowIndexes: changedRows, columnIndexes: IndexSet(integer: 0))
            }
        }
        let selected = groups.firstIndex { $0.id == choices.selectedGroupID } ?? (groups.isEmpty ? nil : 0)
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
        let name = URL(fileURLWithPath: group.copies.first?.path ?? "").lastPathComponent
        cell.name.stringValue = name.isEmpty ? "Matching files" : name
        let parent = URL(fileURLWithPath: group.copies.first?.path ?? "").deletingLastPathComponent()
        cell.folder.stringValue = parent.lastPathComponent.isEmpty ? parent.path : parent.lastPathComponent
        cell.summary.stringValue = "\(group.copies.count.formatted()) copies · \(DiskFormat.bytes(group.extraBytes(keeping: keeps[group.id]))) extra"
        let category = DuplicateFileCategory.category(path: group.copies.first?.path ?? "")
        cell.symbol.image = NSImage(systemSymbolName: category.symbol, accessibilityDescription: nil)
        cell.symbol.contentTintColor = EbbTheme.nativeTide
        cell.toolTip = cell.name.stringValue + "\n" + "\(DiskFormat.bytes(group.size)) each · " + cell.summary.stringValue + "\n" + (group.copies.first?.path ?? "")
        return cell
    }
    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !updating, let row = table?.selectedRow, groups.indices.contains(row) else { return }
        choices.selectedGroupID = groups[row].id
    }
}
