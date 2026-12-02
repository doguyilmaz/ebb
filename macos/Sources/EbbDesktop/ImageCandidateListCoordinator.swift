import AppKit
import EbbRuntime

@MainActor
final class ImageCandidateListCoordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    let choices: ImageSearchChoices
    weak var table: NSTableView?
    private var projection: ImageCandidateProjection?
    private var rankWidth: CGFloat = 24
    private var updating = false
    init(choices: ImageSearchChoices) { self.choices = choices }
    func update(_ projection: ImageCandidateProjection, comparedPath: String?) {
        guard let table else { return }
        updating = true; defer { updating = false }
        let previous = self.projection
        let changed = previous?.id != projection.id
        var revealSelection = false
        if changed {
            let top = table.row(at: NSPoint(x: 1, y: table.visibleRect.minY))
            let anchor = previous.flatMap { $0.rows.indices.contains(top) ? $0.rows[top].candidate.path : nil }
            let offset = top >= 0 ? table.visibleRect.minY - table.rect(ofRow: top).minY : 0
            self.projection = projection
            if previous?.totalCount != projection.totalCount {
                rankWidth = ImageCandidateCell.rankColumnWidth(for: projection.totalCount)
            }
            table.reloadData()
            if previous?.folder == projection.folder, previous?.referencePath == projection.referencePath,
               let anchor, let index = projection.index(for: anchor) {
                table.scroll(NSPoint(x: 0, y: table.rect(ofRow: index).minY + offset))
            } else {
                table.scroll(.zero)
                revealSelection = true
            }
        }
        let selected = comparedPath.flatMap(projection.index(for:))
        let indexes = selected.map { IndexSet(integer: $0) } ?? IndexSet()
        let selectionChanged = table.selectedRowIndexes != indexes
        if selectionChanged { table.selectRowIndexes(indexes, byExtendingSelection: false) }
        if let selected, let comparedPath {
            let restoredToList = changed && previous?.index(for: comparedPath) == nil
            if revealSelection || restoredToList || (selectionChanged && !changed) { table.scrollRowToVisible(selected) }
        }
    }
    func numberOfRows(in tableView: NSTableView) -> Int { projection?.rows.count ?? 0 }
    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? { NativeFileRowView() }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard let projection, let rank = projection.rank(at: row) else { return nil }
        let id = NSUserInterfaceItemIdentifier("visual-candidate")
        let cell = tableView.makeView(withIdentifier: id, owner: self) as? ImageCandidateCell ?? ImageCandidateCell()
        cell.identifier = id; cell.configure(projection.rows[row], position: rank, rankWidth: rankWidth)
        return cell
    }
    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !updating, let row = table?.selectedRow, let projection else { return }
        choices.selectCandidate(at: row, in: projection)
    }
}
