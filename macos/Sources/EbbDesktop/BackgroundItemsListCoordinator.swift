import AppKit
import EbbRuntime

@MainActor
final class BackgroundItemsListCoordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    weak var table: NSTableView?
    private var items: [BackgroundItem] = []
    private var reveal: (String) -> Void = { _ in }
    func update(items: [BackgroundItem], reveal: @escaping (String) -> Void) {
        self.reveal = reveal
        guard self.items != items else { return }
        let selected = table.flatMap { table in itemsPath(at: table.selectedRow) }
        self.items = items
        table?.reloadData()
        if let selected, let index = items.firstIndex(where: { $0.path == selected }) {
            table?.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
        } else { table?.deselectAll(nil) }
    }
    private func itemsPath(at index: Int) -> String? { items.indices.contains(index) ? items[index].path : nil }
    func numberOfRows(in tableView: NSTableView) -> Int { items.count }
    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? { NativeFileRowView() }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard items.indices.contains(row) else { return nil }
        let id = NSUserInterfaceItemIdentifier("background-item")
        let cell = tableView.makeView(withIdentifier: id, owner: self) as? BackgroundItemCell ?? BackgroundItemCell()
        cell.identifier = id
        cell.configure(item: items[row], reveal: reveal)
        return cell
    }
    func detach() { table = nil; items = []; reveal = { _ in } }
}
