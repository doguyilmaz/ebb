import AppKit
import EbbCore

@MainActor
final class AppKeptFilesListCoordinator: NSObject, NSTableViewDelegate, NSTableViewDataSource {
    weak var table: NativeFileTableView?
    weak var scroll: NativeFileScrollView?
    var select: ((String) -> Void)?
    private var locations: [ApplicationInspectionLocation] = []
    private var updating = false
    private(set) var isDetached = false

    func update(_ locations: [ApplicationInspectionLocation], selectedPath: String?, enabled: Bool) {
        guard !isDetached, let table else { return }
        updating = true; defer { updating = false }
        table.isEnabled = enabled
        if self.locations != locations || !self.locations.elementsEqual(locations, by: { FilePathKey.matches($0.path, $1.path) }) {
            let top = table.row(at: NSPoint(x: 1, y: table.visibleRect.minY))
            let anchor = self.locations.indices.contains(top) ? self.locations[top].path : nil
            let offset = top >= 0 ? table.visibleRect.minY - table.rect(ofRow: top).minY : 0
            self.locations = locations; table.reloadData()
            if let anchor, let row = locations.firstIndex(where: { FilePathKey.matches($0.path, anchor) }) {
                scroll?.restore(to: table.rect(ofRow: row).minY + offset)
            } else { scroll?.restore(to: 0) }
        }
        let selected = locations.firstIndex { FilePathKey.matches($0.path, selectedPath) } ?? (locations.isEmpty ? nil : 0)
        let indexes = selected.map { IndexSet(integer: $0) } ?? IndexSet()
        if table.selectedRowIndexes != indexes { table.selectRowIndexes(indexes, byExtendingSelection: false) }
    }
    func numberOfRows(in tableView: NSTableView) -> Int { locations.count }
    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? { NativeFileRowView() }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard locations.indices.contains(row) else { return nil }
        let id = NSUserInterfaceItemIdentifier("kept-location")
        let cell = tableView.makeView(withIdentifier: id, owner: self) as? AppKeptFileCell ?? AppKeptFileCell()
        cell.identifier = id; cell.configure(locations[row]); return cell
    }
    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !updating, !isDetached, let table, table.isEnabled, locations.indices.contains(table.selectedRow) else { return }
        scroll?.cancelRestoration()
        select?(locations[table.selectedRow].path)
    }
    func detach() {
        guard !isDetached else { return }
        isDetached = true; select = nil; locations = []
        table?.delegate = nil; table?.dataSource = nil; table?.isEnabled = false
        table = nil; scroll = nil
    }
}
