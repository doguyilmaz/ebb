import AppKit
import EbbRuntime

@MainActor
final class BackgroundItemsListCoordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate, NSMenuDelegate {
    weak var table: NSTableView?
    weak var scroll: NativeFileScrollView?
    private let state: BackgroundItemsState?
    private var items: [BackgroundItem] = []
    private var reveal: (String) -> Void = { _ in }
    private var context: UUID?
    private var updating = false
    private var detached = false
    init(state: BackgroundItemsState? = nil) { self.state = state }
    func update(items: [BackgroundItem], reveal: @escaping (String) -> Void) {
        guard !detached else { return }; self.reveal = reveal
        let selected = state?.selectedID ?? itemsPath(at: table?.selectedRow ?? -1)
        if self.items != items || context != state?.listContext {
            let position = scroll?.retainedPosition ?? state?.position ?? 0, top = max(0, Int((scroll?.retainedPosition ?? state?.position ?? 0) / 76))
            let same = context == state?.listContext, anchor = same && self.items.indices.contains(top) ? self.items[top].id : nil
            let offset = position - CGFloat(top) * 76
            updating = true; self.items = items; context = state?.listContext; table?.reloadData()
            let retained = anchor.flatMap { id in items.firstIndex { FilePathKey.matches($0.id, id) } }.map { CGFloat($0) * 76 + offset } ?? (same ? position : state?.position ?? 0)
            scroll?.restore(to: retained); updating = false
        }
        let indexes = selected.flatMap { selected in items.firstIndex { FilePathKey.matches($0.id, selected) } }.map { IndexSet(integer: $0) } ?? []
        if table?.selectedRowIndexes != indexes { updating = true; table?.selectRowIndexes(indexes, byExtendingSelection: false); updating = false }
    }
    func scrolled(_ y: CGFloat) { if !updating && !detached { state?.position = y } }
    private func itemsPath(at index: Int) -> String? { items.indices.contains(index) ? items[index].path : nil }
    func numberOfRows(in tableView: NSTableView) -> Int { items.count }
    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !updating, !detached, let row = table?.selectedRow, items.indices.contains(row) else { return }
        state?.selectedID = items[row].id
    }
    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? { NativeFileRowView() }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard !detached, items.indices.contains(row) else { return nil }
        let id = NSUserInterfaceItemIdentifier("background-item")
        let cell = tableView.makeView(withIdentifier: id, owner: self) as? BackgroundItemCell ?? BackgroundItemCell()
        cell.identifier = id; cell.configure(item: items[row]); return cell
    }
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems(); guard !detached, let table else { return }
        let row = table.clickedRow >= 0 ? table.clickedRow : table.selectedRow
        guard items.indices.contains(row) else { return }
        let item = items[row]
        for (title, action, value) in [("Show configuration in Finder", #selector(revealItem(_:)), item.path), ("Copy configuration location", #selector(copyValue(_:)), item.path)] {
            let entry = NSMenuItem(title: title, action: action, keyEquivalent: ""); entry.target = self; entry.representedObject = value; menu.addItem(entry)
        }
        if let executable = item.executable { let entry = NSMenuItem(title: "Copy target", action: #selector(copyValue(_:)), keyEquivalent: ""); entry.target = self; entry.representedObject = executable; menu.addItem(entry) }
    }
    @objc private func revealItem(_ sender: NSMenuItem) { guard !detached, let value = sender.representedObject as? String else { return }; reveal(value) }
    @objc private func copyValue(_ sender: NSMenuItem) { guard !detached, let value = sender.representedObject as? String else { return }; NSPasteboard.general.clearContents(); NSPasteboard.general.setString(value, forType: .string) }
    func detach() {
        table?.enumerateAvailableRowViews { row, _ in row.subviews.compactMap { $0 as? BackgroundItemCell }.forEach { $0.appIcon.detach() } }
        detached = true; table?.menu?.delegate = nil; table?.menu = nil; table?.delegate = nil; table?.dataSource = nil; table?.reloadData()
        scroll?.didScroll = nil; table = nil; scroll = nil; items = []; reveal = { _ in }
    }
}
