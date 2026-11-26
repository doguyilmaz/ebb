import AppKit
import EbbRuntime

@MainActor
final class BrewPackageListCoordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    let state: any BrewPackageListing
    weak var table: NativeFileTableView?
    weak var scroll: NativeFileScrollView?
    private var rows: [BrewPackage] = []
    private var activity: BrewPackageActivity?
    private var context: UUID?
    private var updating = false
    private var lastRevealRequest: UUID?
    private(set) var detached = false
    init(state: any BrewPackageListing) { self.state = state }
    func update(activity: BrewPackageActivity? = nil) {
        guard !detached else { return }
        let previousActivity = self.activity
        self.activity = activity
        if rows != state.listing || context != state.listContext {
            let position = scroll?.retainedPosition ?? state.position, top = max(0, Int((scroll?.retainedPosition ?? state.position) / 76))
            let sameContext = context == state.listContext
            let anchor = sameContext && rows.indices.contains(top) ? rows[top].id : nil
            let offset = position - CGFloat(top) * 76
            updating = true; rows = state.listing; context = state.listContext; table?.reloadData()
            let retained = anchor.flatMap { id in rows.firstIndex { $0.id == id } }.map { CGFloat($0) * 76 + offset } ?? (sameContext ? position : state.position)
            scroll?.restore(to: retained); updating = false
        } else if previousActivity != activity, let table {
            // Phase changes affect at most the old and new target. Keep visible
            // cells, their app icons and the scroll anchor in place.
            table.enumerateAvailableRowViews { _, row in
                guard self.rows.indices.contains(row) else { return }
                let package = self.rows[row]
                guard package.id == previousActivity?.packageID || package.id == activity?.packageID,
                      let cell = table.view(atColumn: 0, row: row, makeIfNecessary: false) as? BrewPackageCell else { return }
                cell.updateStatus(for: package, activity: activity)
            }
        }
        let selected = state.selected.flatMap { package in rows.firstIndex { $0.id == package.id } }.map { IndexSet(integer: $0) } ?? []
        if table?.selectedRowIndexes != selected { updating = true; table?.selectRowIndexes(selected, byExtendingSelection: false); updating = false }
    }
    func scrolled(_ y: CGFloat) { if !updating && !detached { state.position = y } }
    func revealSelection(request: UUID?) {
        guard !detached, let request, request != lastRevealRequest, let table, table.selectedRow >= 0 else { return }
        lastRevealRequest = request
        scroll?.cancelRestoration()
        table.scrollRowToVisible(table.selectedRow)
    }
    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }
    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !detached, !updating, let row = table?.selectedRow, rows.indices.contains(row) else { return }
        state.selectedID = rows[row].id
    }
    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? { NativeFileRowView() }
    func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        guard !detached, rows.indices.contains(row), let id = column?.identifier else { return nil }
        let cell = tableView.makeView(withIdentifier: id, owner: self) as? BrewPackageCell ?? BrewPackageCell()
        cell.identifier = id; cell.configure(rows[row], activity: activity); return cell
    }
    func detach() {
        table?.enumerateAvailableRowViews { row, _ in row.subviews.compactMap { $0 as? BrewPackageCell }.forEach { $0.appIcon.detach() } }
        detached = true; table?.delegate = nil; table?.dataSource = nil; table?.reloadData(); scroll?.didScroll = nil
        table = nil; scroll = nil; rows = []
    }
}
