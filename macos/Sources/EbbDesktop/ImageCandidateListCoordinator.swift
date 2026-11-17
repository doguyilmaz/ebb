import AppKit
import EbbRuntime

@MainActor
final class ImageCandidateListCoordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    let choices: ImageSearchChoices
    weak var table: NSTableView?
    private var rows: [ImageSimilarityComparison] = []
    private var id: String?
    private var paths: [String] = []
    private var updating = false
    init(choices: ImageSearchChoices) { self.choices = choices }
    func update(_ rows: [ImageSimilarityComparison], resultID: String) {
        guard let table else { return }
        updating = true; defer { updating = false }
        let paths = rows.map { $0.candidate.path }
        if id != resultID || self.paths != paths {
            let top = table.row(at: NSPoint(x: 1, y: table.visibleRect.minY))
            let anchor = self.paths.indices.contains(top) ? self.paths[top] : nil
            let offset = top >= 0 ? table.visibleRect.minY - table.rect(ofRow: top).minY : 0
            let sameResult = id == resultID
            self.rows = rows; self.paths = paths; id = resultID; table.reloadData()
            if sameResult, let anchor, let index = paths.firstIndex(of: anchor) { table.scroll(NSPoint(x: 0, y: table.rect(ofRow: index).minY + offset)) }
            else { table.scroll(.zero) }
        }
        let selected = paths.firstIndex { $0 == choices.selectedPath } ?? (rows.isEmpty ? nil : 0)
        let indexes = selected.map { IndexSet(integer: $0) } ?? IndexSet()
        if table.selectedRowIndexes != indexes { table.selectRowIndexes(indexes, byExtendingSelection: false) }
    }
    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }
    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? { NativeFileRowView() }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard rows.indices.contains(row) else { return nil }
        let id = NSUserInterfaceItemIdentifier("visual-candidate")
        let cell = tableView.makeView(withIdentifier: id, owner: self) as? ImageCandidateCell ?? ImageCandidateCell()
        cell.identifier = id; cell.configure(rows[row], position: row + 1)
        return cell
    }
    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !updating, let row = table?.selectedRow, rows.indices.contains(row) else { return }
        choices.selectedPath = rows[row].candidate.path
    }
}
