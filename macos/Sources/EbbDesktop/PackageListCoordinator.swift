import AppKit

@MainActor
final class PackageListCoordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    let state: PackageBrowserState
    weak var table: NativeFileTableView?
    weak var scroll: NativeFileScrollView?
    private var rows: [PackageEntry] = []
    private var context: UUID?
    private var updating = false
    private var interactive = true
    private(set) var generation = UUID()
    private(set) var isDetached = false
    var copy: (String) -> Void = { NSPasteboard.general.clearContents(); NSPasteboard.general.setString($0, forType: .string) }
    init(state: PackageBrowserState) { self.state = state }
    func update() {
        guard !isDetached else { return }
        if rows != state.listing || context != state.listContext {
            let position = scroll?.retainedPosition ?? state.position
            let top = max(0, Int(position / 64))
            let anchor = context == state.listContext && rows.indices.contains(top) ? rows[top].id : nil
            let offset = position - CGFloat(top) * 64
            updating = true; generation = UUID(); rows = state.listing
            let sameContext = context == state.listContext; context = state.listContext
            table?.reloadData()
            let retained = anchor.flatMap { id in rows.firstIndex { $0.id == id } }.map { CGFloat($0) * 64 + offset } ?? (sameContext ? position : state.position)
            scroll?.restore(to: retained); updating = false
        }
        let selection = rows.firstIndex { $0.id == state.selectedID }.map { IndexSet(integer: $0) } ?? []
        if table?.selectedRowIndexes != selection { updating = true; table?.selectRowIndexes(selection, byExtendingSelection: false); updating = false }
    }
    func setInteractive(_ value: Bool) { if interactive != value && !isDetached { interactive = value; generation = UUID(); table?.isEnabled = value } }
    func didScroll(_ position: CGFloat) { if !updating && !isDetached { state.position = position } }
    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }
    func selectionShouldChange(in tableView: NSTableView) -> Bool { interactive && !isDetached }
    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !updating, interactive, !isDetached, let row = table?.selectedRow else { return }
        state.select(rows.indices.contains(row) ? rows[row].id : nil)
    }
    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? { NativeFileRowView() }
    func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        guard rows.indices.contains(row), let id = column?.identifier else { return nil }
        let cell = tableView.makeView(withIdentifier: id, owner: self) as? PackageListCell ?? PackageListCell()
        cell.identifier = id; cell.configure(rows[row]); return cell
    }
    func action(row: Int) -> PackageRowAction? {
        guard !isDetached, interactive, rows.indices.contains(row) else { return nil }
        return PackageRowAction(generation: generation, id: rows[row].id)
    }
    func entry(for action: PackageRowAction) -> PackageEntry? {
        guard !isDetached, interactive, action.generation == generation else { return nil }
        return rows.first { $0.id == action.id }
    }
    func menu(row: Int) -> NSMenu? {
        guard let action = action(row: row) else { return nil }
        let item = NSMenuItem(title: "Copy package name", action: #selector(copyName(_:)), keyEquivalent: "")
        item.target = self; item.representedObject = action
        let menu = NSMenu(); menu.addItem(item); return menu
    }
    @objc private func copyName(_ item: NSMenuItem) { if let action = item.representedObject as? PackageRowAction, let entry = entry(for: action) { copy(entry.name) } }
    func detach() {
        guard !isDetached else { return }
        isDetached = true; generation = UUID()
        table?.delegate = nil; table?.dataSource = nil; table?.contextMenuProvider = nil; table?.keyHandler = nil; table?.reloadData()
        scroll?.didScroll = nil; rows = []; copy = { _ in }; table = nil; scroll = nil
    }
}
