import AppKit

@MainActor
final class PaletteResultsCoordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    weak var table: PaletteTableView?
    var select: (String) -> Void = { _ in }
    var choose: (String) -> Void = { _ in }
    var cancel: () -> Void = { }
    private var rows: [PaletteResultRow] = []
    private var signature: [String] = []
    private var selectedID: String?
    private var applying = false
    func update(_ commands: [PaletteCommand], selectedID: String?) {
        guard let table else { return }
        let next = commands.flatMap { [$0.id, $0.title, $0.hint, $0.symbol, $0.group.rawValue, $0.file.map { String($0.alloc) } ?? ""] }
        let previousRow = table.selectedRow
        applying = true
        if signature != next {
            rows = PaletteResultRow.rows(commands)
            signature = next
            table.reloadData()
        }
        let moved = self.selectedID != selectedID
        self.selectedID = selectedID
        if let row = rows.firstIndex(where: { if case .command(let entry) = $0 { entry.id == selectedID } else { false } }) {
            if table.selectedRow != row {
                table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
            }
            if moved || previousRow != row {
                let scroll = table.enclosingScrollView as? NativeFileScrollView
                if table.visibleRect.height > 0 {
                    scroll?.cancelRestoration()
                    table.scrollRowToVisible(row)
                } else {
                    scroll?.restore(to: table.rect(ofRow: max(0, row - 1)).minY)
                }
            }
        } else { table.deselectAll(nil) }
        applying = false
        refreshShortcuts()
    }
    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }
    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        if case .heading = rows[row] { 28 } else { 56 }
    }
    func tableView(_ tableView: NSTableView, isGroupRow row: Int) -> Bool {
        if case .heading = rows[row] { true } else { false }
    }
    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool { !self.tableView(tableView, isGroupRow: row) }
    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? { PaletteSelectionRowView() }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        switch rows[row] {
        case .heading(let group):
            let id = NSUserInterfaceItemIdentifier("heading")
            let cell = tableView.makeView(withIdentifier: id, owner: self) as? PaletteHeadingCell ?? PaletteHeadingCell()
            cell.identifier = id
            cell.title.stringValue = group.rawValue
            return cell
        case .command(let entry):
            let id = NSUserInterfaceItemIdentifier("result")
            let cell = tableView.makeView(withIdentifier: id, owner: self) as? PaletteResultCell ?? PaletteResultCell()
            cell.identifier = id
            cell.name.stringValue = entry.title
            cell.detail.stringValue = entry.hint
            cell.detail.isHidden = entry.hint.isEmpty
            let file = entry.file
            cell.size.stringValue = file.map { DiskFormat.bytes($0.alloc) + " on disk" } ?? ""
            cell.size.isHidden = file == nil
            cell.symbol.image = NSImage(systemSymbolName: entry.symbol, accessibilityDescription: nil)
            cell.shortcut.isHidden = entry.id != selectedID
            let explanation = file?.path ?? entry.hint
            cell.toolTip = explanation.isEmpty ? entry.title : entry.title + "\n" + explanation
            cell.setAccessibilityHelp(file?.path)
            cell.needsLayout = true
            return cell
        }
    }
    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !applying, let table, rows.indices.contains(table.selectedRow), case .command(let entry) = rows[table.selectedRow] else { return }
        selectedID = entry.id
        select(entry.id)
        refreshShortcuts()
    }
    @objc func clicked(_ sender: NSTableView) {
        guard rows.indices.contains(sender.clickedRow), case .command(let entry) = rows[sender.clickedRow] else { return }
        choose(entry.id)
    }
    func chooseSelected() {
        guard let table, rows.indices.contains(table.selectedRow), case .command(let entry) = rows[table.selectedRow] else { return }
        choose(entry.id)
    }
    private func refreshShortcuts() {
        guard let table else { return }
        let visible = table.rows(in: table.visibleRect)
        guard visible.location != NSNotFound else { return }
        for row in visible.location..<visible.upperBound {
            if let cell = table.view(atColumn: 0, row: row, makeIfNecessary: false) as? PaletteResultCell {
                cell.shortcut.isHidden = row != table.selectedRow
            }
        }
    }
}

private final class PaletteHeadingCell: NSTableCellView {
    let title = NSTextField(labelWithString: "")

    override init(frame: NSRect) {
        super.init(frame: frame)
        title.font = .systemFont(ofSize: 12, weight: .semibold)
        title.textColor = .secondaryLabelColor
        addSubview(title)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func layout() {
        super.layout()
        title.frame = CGRect(x: 14, y: 4, width: max(0, bounds.width - 28), height: 18)
    }
}

private final class PaletteSelectionRowView: NSTableRowView {
    override var interiorBackgroundStyle: NSView.BackgroundStyle { .normal }
    override func drawSelection(in dirtyRect: NSRect) {
        EbbTheme.nativeTide.withAlphaComponent(isEmphasized ? 0.10 : 0.05).setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 7, dy: 2), xRadius: 8, yRadius: 8).fill()
        EbbTheme.nativeTide.withAlphaComponent(isEmphasized ? 0.72 : 0.35).setFill()
        NSBezierPath(roundedRect: CGRect(x: 7, y: 12, width: 2, height: max(0, bounds.height - 24)), xRadius: 1, yRadius: 1).fill()
    }
}
