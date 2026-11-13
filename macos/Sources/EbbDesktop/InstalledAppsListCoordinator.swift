import AppKit
import EbbCore
import SwiftUI

@MainActor
final class InstalledAppsListCoordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    var selection: Binding<String?>
    weak var table: NSTableView?
    private var apps: [InstalledApp] = []
    private var running: Set<String> = []
    private var updating = false

    init(selection: Binding<String?>) { self.selection = selection }

    func update(apps: [InstalledApp], running: Set<String>) {
        updating = true
        defer { updating = false }
        if self.apps != apps || self.running != running {
            self.apps = apps
            self.running = running
            table?.reloadData()
        }
        let index = apps.firstIndex { $0.path == selection.wrappedValue } ?? -1
        if table?.selectedRow != index {
            table?.selectRowIndexes(index < 0 ? [] : IndexSet(integer: index), byExtendingSelection: false)
            if index >= 0 { table?.scrollRowToVisible(index) }
        }
    }

    func numberOfRows(in tableView: NSTableView) -> Int { apps.count }
    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? { NativeFileRowView() }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard apps.indices.contains(row) else { return nil }
        let id = NSUserInterfaceItemIdentifier("app")
        let cell = tableView.makeView(withIdentifier: id, owner: self) as? InstalledAppListCell ?? InstalledAppListCell()
        cell.identifier = id
        cell.configure(app: apps[row], running: running.contains(apps[row].path))
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !updating, let row = table?.selectedRow, apps.indices.contains(row) else { return }
        selection.wrappedValue = apps[row].path
    }
}
