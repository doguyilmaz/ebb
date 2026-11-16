import AppKit
import EbbCore

@MainActor
final class DuplicateMatchListCoordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    let choices: DuplicateChoices
    weak var table: NSTableView?
    private var groups: [DuplicateGroup] = []
    private var updating = false
    init(choices: DuplicateChoices) { self.choices = choices }
    func update(_ groups: [DuplicateGroup]) {
        guard let table else { return }
        updating = true
        defer { updating = false }
        if self.groups != groups { self.groups = groups; table.reloadData() }
        let selected = groups.firstIndex { $0.id == choices.selectedGroupID } ?? (groups.isEmpty ? nil : 0)
        let indexes = selected.map { IndexSet(integer: $0) } ?? IndexSet()
        if table.selectedRowIndexes != indexes { table.selectRowIndexes(indexes, byExtendingSelection: false) }
    }
    func numberOfRows(in tableView: NSTableView) -> Int { groups.count }
    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? { NativeFileRowView() }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard groups.indices.contains(row) else { return nil }
        let group = groups[row], id = NSUserInterfaceItemIdentifier("match")
        let cell = tableView.makeView(withIdentifier: id, owner: self) as? DuplicateFileNameCell ?? DuplicateFileNameCell()
        cell.identifier = id
        let name = URL(fileURLWithPath: group.copies.first?.path ?? "").lastPathComponent
        cell.name.stringValue = name.isEmpty ? "Matching files" : name
        let folder = URL(fileURLWithPath: group.copies.first?.path ?? "").deletingLastPathComponent().lastPathComponent
        cell.location.stringValue = "\(group.copies.count.formatted()) copies · \(folder)"
        cell.symbol.image = NSImage(systemSymbolName: "doc.on.doc", accessibilityDescription: nil)
        cell.symbol.contentTintColor = EbbTheme.nativePalette[1]
        cell.toolTip = cell.name.stringValue + "\n" + "\(DiskFormat.bytes(group.size)) each · " + cell.location.stringValue
        return cell
    }
    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !updating, let row = table?.selectedRow, groups.indices.contains(row) else { return }
        choices.selectedGroupID = groups[row].id
    }
}
