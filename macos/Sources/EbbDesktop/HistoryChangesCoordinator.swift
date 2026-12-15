import AppKit
import EbbCore

@MainActor
final class HistoryChangesCoordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    let state: HistoryState
    weak var table: NativeFileTableView?
    weak var scroll: NativeFileScrollView?
    weak var header: HistoryChangesHeader?
    var open: (String) -> Void = { _ in }
    var canOpen: (String) -> Bool = { _ in true }
    var copy: (String) -> Void = { NSPasteboard.general.clearContents(); NSPasteboard.general.setString($0, forType: .string) }
    private var rows: [Change] = []
    private var root = ""
    private var key = ""
    private var maximum = 1.0
    private var interactive = true
    private var updating = false
    private(set) var generation = UUID()
    private(set) var isDetached = false
    init(state: HistoryState) { self.state = state }

    func update(rows: [Change], key: String, root: String) {
        guard !isDetached else { return }
        let redraw = self.root != root || self.rows != rows
        guard self.key != key || redraw else { return }
        self.root = root
        let selected = self.key == key ? table.flatMap { table in self.rows.indices.contains(table.selectedRow) ? self.rows[table.selectedRow].path : nil } : nil
        let position = state.changeContext == key ? state.changePosition : 0
        updating = true
        generation = UUID(); self.rows = rows; self.key = key
        state.changeContext = key
        // A more specific search can leave every visible value unchanged.
        // Still retire old actions and reset the selection for the new query.
        if redraw {
            maximum = Double(rows.reduce(1) { max($0, $1.delta.magnitude) })
            table?.reloadData()
        }
        let index = selected.flatMap { path in rows.firstIndex { $0.path == path } }
        table?.selectRowIndexes(index.map { IndexSet(integer: $0) } ?? [], byExtendingSelection: false)
        scroll?.restore(to: position); updating = false
        header?.needsLayout = true
    }
    func didScroll(_ position: CGFloat) { if !updating && !isDetached { state.changePosition = position } }
    func setInteractive(_ value: Bool) {
        guard !isDetached, interactive != value else { return }
        interactive = value; generation = UUID(); table?.isEnabled = value
    }
    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }
    func selectionShouldChange(in tableView: NSTableView) -> Bool { interactive && !isDetached }
    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !updating, interactive, !isDetached, let table else { return }
        let focus = rows.indices.contains(table.selectedRow) ? HistoryChangeFocus(context: key, path: rows[table.selectedRow].path) : nil
        if state.focusedChange != focus { state.focusedChange = focus }
    }
    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? { NativeFileRowView() }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard rows.indices.contains(row), let column = tableColumn else { return nil }
        let change = rows[row]; let id = column.identifier
        if id.rawValue == "folder" {
            let cell = tableView.makeView(withIdentifier: id, owner: self) as? HistoryChangeNameCell ?? HistoryChangeNameCell()
            cell.identifier = id; cell.configure(change, root: root); return cell
        }
        if id.rawValue == "delta" {
            let cell = tableView.makeView(withIdentifier: id, owner: self) as? HistoryChangeDeltaCell ?? HistoryChangeDeltaCell()
            cell.identifier = id; cell.configure(change, maximum: maximum); return cell
        }
        let cell = tableView.makeView(withIdentifier: id, owner: self) as? NativeFileValueCell ?? NativeFileValueCell()
        cell.identifier = id
        cell.leadingInset = 8
        cell.trailingInset = 16
        cell.value.font = .monospacedDigitSystemFont(ofSize: 14, weight: .regular)
        cell.value.textColor = .secondaryLabelColor; cell.value.alignment = .right
        cell.value.stringValue = DiskFormat.bytes(id.rawValue == "before" ? change.before : change.after)
        return cell
    }
    func action(row: Int) -> HistoryChangeAction? {
        guard interactive, !isDetached, rows.indices.contains(row) else { return nil }
        return .init(generation: generation, path: rows[row].path)
    }
    func activate(_ action: HistoryChangeAction) { if valid(action), canOpen(action.path) { open(action.path) } }
    private func valid(_ action: HistoryChangeAction) -> Bool { !isDetached && interactive && generation == action.generation && rows.contains { $0.path == action.path } }
    @objc func openSelected() { if let row = table?.selectedRow, let action = action(row: row) { activate(action) } }
    func handleKey(_ event: NSEvent) -> Bool {
        guard interactive, !isDetached, event.keyCode == 36 else { return false }
        openSelected(); return true
    }
    func menu(row: Int) -> NSMenu? {
        guard let action = action(row: row) else { return nil }
        let menu = NSMenu()
        let copy = ("Copy location", #selector(copyItem(_:)))
        let actions = canOpen(action.path) ? [("Open in current scan", #selector(openItem(_:))), copy] : [copy]
        for (title, selector) in actions {
            let item = NSMenuItem(title: title, action: selector, keyEquivalent: "")
            item.target = self; item.representedObject = action; menu.addItem(item)
        }
        return menu
    }
    @objc private func openItem(_ item: NSMenuItem) { if let action = item.representedObject as? HistoryChangeAction { activate(action) } }
    @objc private func copyItem(_ item: NSMenuItem) { if let action = item.representedObject as? HistoryChangeAction, valid(action) { copy(action.path) } }
    func tableViewColumnDidResize(_ notification: Notification) { header?.needsLayout = true }
    func detach() {
        guard !isDetached else { return }
        isDetached = true; generation = UUID()
        table?.delegate = nil; table?.dataSource = nil; table?.target = nil; table?.doubleAction = nil
        table?.contextMenuProvider = nil; table?.keyHandler = nil; table?.reloadData()
        scroll?.didScroll = nil; header?.table = nil
        table = nil; scroll = nil; header = nil; rows = []; open = { _ in }; copy = { _ in }; canOpen = { _ in false }
    }
}
