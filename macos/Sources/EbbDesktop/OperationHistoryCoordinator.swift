import AppKit
import EbbCore

@MainActor
final class OperationHistoryCoordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    let state: OperationHistoryState
    weak var table: NativeFileTableView?
    weak var scroll: NativeFileScrollView?
    weak var header: OperationHistoryHeader?
    var reveal: (String) -> Void = { _ in }
    var copy: (String) -> Void = { NSPasteboard.general.clearContents(); NSPasteboard.general.setString($0, forType: .string) }
    private var rows: [OperationReceipt] = []
    private var context = ""
    private var shownSelectionRequest: UUID?
    private var revealSelection = false
    private var updating = false
    private var interactive = true
    private(set) var generation = UUID()
    private(set) var isDetached = false
    init(state: OperationHistoryState) { self.state = state }

    func update(rows: [OperationReceipt], context: String) {
        guard !isDetached else { return }
        if shownSelectionRequest != state.selectionRevealRequest {
            shownSelectionRequest = state.selectionRevealRequest
            revealSelection = shownSelectionRequest != nil
        }
        if self.context != context || self.rows != rows {
            let same = self.context == context
            let position = state.positionContext == context ? state.position : 0
            let topIndex = table.map { $0.row(at: NSPoint(x: 1, y: position)) } ?? -1
            let anchor = same && self.rows.indices.contains(topIndex) ? self.rows[topIndex].id : nil
            let withinRow = topIndex >= 0 ? position-Double(topIndex)*64 : 0
            updating = true; generation = UUID(); self.rows = rows; self.context = context
            state.positionContext = context; table?.reloadData()
            let retained = anchor.flatMap { id in rows.firstIndex { $0.id == id } }.map { Double($0)*64+withinRow } ?? position
            scroll?.restore(to: retained); updating = false
            header?.needsLayout = true
        }
        let selected = state.selectedID.flatMap { id in rows.firstIndex { $0.id == id } }
        let indexes = selected.map { IndexSet(integer: $0) } ?? []
        if table?.selectedRowIndexes != indexes { updating = true; table?.selectRowIndexes(indexes, byExtendingSelection: false); updating = false }
        if revealSelection, let selected, let scroll {
            revealSelection = false
            scroll.restore(to: scroll.retainedPosition, revealingRow: selected)
        }
    }
    func didScroll(_ position: CGFloat) { if !updating && !isDetached { state.position = position } }
    func setInteractive(_ value: Bool) { if !isDetached && interactive != value { interactive = value; generation = UUID(); table?.isEnabled = value } }
    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }
    func selectionShouldChange(in tableView: NSTableView) -> Bool { interactive && !isDetached }
    func tableViewSelectionDidChange(_ notification: Notification) {
        guard interactive, !updating, !isDetached, let row = table?.selectedRow else { return }
        state.selectReceipt(rows.indices.contains(row) ? rows[row].id : nil)
    }
    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? { NativeFileRowView() }
    func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        guard rows.indices.contains(row), let column else { return nil }
        let receipt = rows[row], id = column.identifier
        let groupedRestore = state.resultPlanID == nil ? nil : receipt.restoredAt
        if id.rawValue == "item" {
            let cell = tableView.makeView(withIdentifier: id, owner: self) as? OperationReceiptCell ?? OperationReceiptCell()
            cell.identifier = id; cell.configure(receipt); return cell
        }
        if id.rawValue == "outcome" {
            let cell = tableView.makeView(withIdentifier: id, owner: self) as? OperationOutcomeCell ?? OperationOutcomeCell()
            cell.identifier = id; cell.configure(receipt, groupedRestore: groupedRestore != nil); return cell
        }
        if id.rawValue == "when" {
            let cell = tableView.makeView(withIdentifier: id, owner: self) as? OperationDateCell ?? OperationDateCell()
            cell.identifier = id; cell.configure(groupedRestore ?? receipt.operation.time); return cell
        }
        let cell = tableView.makeView(withIdentifier: id, owner: self) as? NativeFileValueCell ?? NativeFileValueCell()
        if cell.identifier == nil {
            cell.identifier = id
            cell.leadingInset = 8
            cell.trailingInset = 16
            cell.value.font = .monospacedDigitSystemFont(ofSize: 14, weight: .regular)
            cell.value.textColor = .secondaryLabelColor; cell.value.alignment = .right
        }
        let size = receipt.sizeLabel
        let text = receipt.operation.result == "done" ? size : "—"
        let hint = receipt.showsReviewedSize ? "Reviewed size: \(size)" : size
        if cell.value.stringValue != text { cell.value.stringValue = text }
        if cell.toolTip != hint { cell.toolTip = hint }
        return cell
    }
    func action(row: Int) -> OperationHistoryAction? {
        guard interactive, !isDetached, rows.indices.contains(row) else { return nil }
        return .init(generation: generation, id: rows[row].id)
    }
    func receipt(for action: OperationHistoryAction) -> OperationReceipt? {
        guard !isDetached, interactive, action.generation == generation else { return nil }
        return rows.first { $0.id == action.id }
    }
    @objc func inspectSelected() { if let row = table?.selectedRow, let action = action(row: row), let receipt = receipt(for: action) { state.selectReceipt(receipt.id) } }
    func handleKey(_ event: NSEvent) -> Bool { guard interactive, !isDetached, event.keyCode == 36 else { return false }; inspectSelected(); return true }
    func menu(row: Int) -> NSMenu? {
        guard let action = action(row: row), let receipt = receipt(for: action) else { return nil }
        let menu = NSMenu()
        if receipt.restored && !receipt.operation.path.isEmpty || receipt.remainderLocation != nil || receipt.trashLocation != nil {
            let title = receipt.restored ? "Show restored file" : receipt.remainderLocation != nil ? "Show remainder in Finder" : "Show in Trash"
            let item = NSMenuItem(title: title, action: #selector(revealItem(_:)), keyEquivalent: "")
            item.target = self; item.representedObject = action; menu.addItem(item)
        }
        if !receipt.operation.path.isEmpty {
            let item = NSMenuItem(title: "Copy original location", action: #selector(copyItem(_:)), keyEquivalent: "")
            item.target = self; item.representedObject = action; menu.addItem(item)
        }
        return menu.items.isEmpty ? nil : menu
    }
    @objc private func revealItem(_ item: NSMenuItem) {
        guard let action = item.representedObject as? OperationHistoryAction, let receipt = receipt(for: action) else { return }
        if receipt.restored { reveal(receipt.operation.path) }
        else if let path = receipt.remainderLocation ?? receipt.trashLocation { reveal(path) }
    }
    @objc private func copyItem(_ item: NSMenuItem) { if let action = item.representedObject as? OperationHistoryAction, let receipt = receipt(for: action) { copy(receipt.operation.path) } }
    func tableViewColumnDidResize(_ notification: Notification) { header?.needsLayout = true }
    func detach() {
        guard !isDetached else { return }
        isDetached = true; generation = UUID()
        table?.delegate = nil; table?.dataSource = nil; table?.target = nil; table?.doubleAction = nil
        table?.contextMenuProvider = nil; table?.keyHandler = nil; table?.reloadData()
        scroll?.didScroll = nil; header?.table = nil
        table = nil; scroll = nil; header = nil; rows = []; reveal = { _ in }; copy = { _ in }
    }
}
