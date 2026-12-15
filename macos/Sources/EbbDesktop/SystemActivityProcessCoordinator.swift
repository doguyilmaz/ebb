import AppKit
import EbbRuntime

@MainActor
final class SystemActivityProcessCoordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    let state: SystemActivityProcessState
    weak var table: NSTableView?
    weak var scroll: NativeFileScrollView?
    weak var header: SystemActivityProcessHeader?
    var copy: (String) -> Void = { NSPasteboard.general.clearContents(); NSPasteboard.general.setString($0, forType: .string) }
    private let owner: UUID
    private var context = UUID()
    private var rows: [SystemActivityProcess] = []
    private var rank: SystemActivityProcessRank?
    private var updating = false
    private var interactive = true
    private(set) var isDetached = false
    private var owns: Bool { !isDetached && state.owns(owner) }
    init(state: SystemActivityProcessState) {
        self.state = state; owner = state.admit(); super.init()
        state.installCopy(owner) { [weak self] in self?.copyDisplayed(for: $0) }
    }

    func update(rows input: [SystemActivityProcess], rank: SystemActivityProcessRank) {
        guard owns, self.rank != rank || rows != input else { return }
        var seen: Set<SystemActivityProcessID> = []
        let rows = input.filter { seen.insert($0.id).inserted }
        guard self.rows != rows || self.rank != rank else { return }
        updating = true; defer { updating = false }
        if let previous = self.rank { state.viewports[previous] = viewport(); state.selections[previous] = selectedIDs }
        let viewport = state.viewports[rank]
        let structureChanged = !self.rows.elementsEqual(rows, by: { $0.id == $1.id })
        let rankChanged = self.rank != rank
        if rankChanged { context = UUID() }
        self.rank = rank; self.rows = rows
        if structureChanged { table?.reloadData() } else { refreshVisible() }
        let selected = (state.selections[rank] ?? []).intersection(seen)
        state.selections[rank] = selected
        let indexes = IndexSet(rows.indices.filter { selected.contains(rows[$0].id) })
        if table?.selectedRowIndexes != indexes { table?.selectRowIndexes(indexes, byExtendingSelection: false) }
        // Numeric/name changes keep the same row geometry. Scheduling a passive
        // restoration here would overwrite a newer scroll before the next layout.
        if structureChanged || rankChanged {
            if let viewport {
                let position = viewport.id.flatMap { id in rows.firstIndex { $0.id == id } }.map { CGFloat($0) * 38 + viewport.offset } ?? viewport.position
                scroll?.restore(to: position)
            } else { scroll?.restore(to: 0) }
        }
        let cpuUnknown = rank == .cpu && !rows.contains { $0.cpuPercent?.isFinite == true }
        table?.setAccessibilityLabel(cpuUnknown ? "Processes · CPU rates unavailable" : "Top \(rank.title) processes")
        header?.needsLayout = true
    }
    private var selectedIDs: Set<SystemActivityProcessID> {
        Set((table?.selectedRowIndexes ?? []).compactMap { rows.indices.contains($0) ? rows[$0].id : nil })
    }
    private func viewport() -> SystemActivityProcessViewport {
        let position = max(0, scroll?.retainedPosition ?? 0), top = Int(position / 38)
        return .init(id: rows.indices.contains(top) ? rows[top].id : nil, offset: position - CGFloat(top) * 38, position: position)
    }
    func didScroll(_ position: CGFloat) { if owns, !updating, let rank { state.viewports[rank] = viewport() } }
    func setInteractive(_ value: Bool) {
        guard owns, interactive != value else { return }
        interactive = value; context = UUID(); table?.isEnabled = value
    }
    var canCopy: Bool { owns && interactive && rank == state.rank && !selectedIDs.isEmpty }
    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }
    func selectionShouldChange(in tableView: NSTableView) -> Bool { owns && interactive && rank == state.rank }
    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? { NativeFileRowView() }
    func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        guard owns, let column, rows.indices.contains(row) else { return nil }
        let cell = tableView.makeView(withIdentifier: column.identifier, owner: self) as? NativeFileValueCell ?? NativeFileValueCell()
        cell.identifier = column.identifier; configure(cell, process: rows[row], column: column); return cell
    }
    private func configure(_ cell: NativeFileValueCell, process: SystemActivityProcess, column: NSTableColumn) {
        let id = column.identifier.rawValue
        let text = switch id {
        case "process": process.name
        case "pid": String(process.id.pid)
        case "cpu": SystemActivityFormat.percent(process.cpuPercent.map { $0 / 100 })
        default: SystemActivityFormat.memory(process.residentBytes)
        }
        cell.leadingInset = id == "process" ? 14 : 8
        cell.trailingInset = 14
        cell.value.font = id == "process" ? .systemFont(ofSize: 14, weight: .medium) : .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        cell.value.textColor = id == "pid" ? .secondaryLabelColor : .labelColor
        cell.value.alignment = id == "process" ? .left : .right
        cell.value.lineBreakMode = id == "process" ? .byTruncatingMiddle : .byTruncatingTail
        if cell.value.stringValue != text { cell.value.stringValue = text }
        cell.value.setAccessibilityLabel(column.title); cell.toolTip = text
    }
    private func refreshVisible() {
        guard let table else { return }
        let visible = table.rows(in: table.visibleRect)
        guard visible.location != NSNotFound, visible.location < min(visible.upperBound, rows.count) else { return }
        for row in visible.location..<min(visible.upperBound, rows.count) {
            for column in table.tableColumns.indices {
                if let cell = table.view(atColumn: column, row: row, makeIfNecessary: false) as? NativeFileValueCell { configure(cell, process: rows[row], column: table.tableColumns[column]) }
            }
        }
    }
    func tableViewSelectionDidChange(_ notification: Notification) {
        guard owns, interactive, !updating, let rank, rank == state.rank else { return }
        scroll?.cancelRestoration(); state.selections[rank] = selectedIDs
    }
    func action(kind: SystemActivityProcessCopyKind) -> SystemActivityProcessCopyAction? {
        canCopy ? .init(context: context, ids: selectedIDs, kind: kind) : nil
    }
    func activate(_ action: SystemActivityProcessCopyAction) {
        guard owns, interactive, rank == state.rank, action.context == context, !action.ids.isEmpty else { return }
        let chosen = rows.filter { action.ids.contains($0.id) }
        guard chosen.count == action.ids.count else { return }
        let text = switch action.kind {
        case .readings: "Process\tPID\tCPU\tMemory\n" + chosen.map(\.clipboardReading).joined(separator: "\n")
        case .names: chosen.map(\.name).joined(separator: "\n")
        case .pids: chosen.map { String($0.id.pid) }.joined(separator: "\n")
        }
        copy(text)
    }
    @objc func copySelected(_ sender: Any?) { if let action = action(kind: .readings) { activate(action) } }
    private func copyDisplayed(for rank: SystemActivityProcessRank) {
        guard owns, interactive, self.rank == rank, state.rank == rank, !rows.isEmpty else { return }
        let chosen = selectedIDs.isEmpty ? Set(rows.map(\.id)) : selectedIDs
        activate(.init(context: context, ids: chosen, kind: .readings))
    }
    func menu(row: Int) -> NSMenu? {
        guard owns, interactive, rank == state.rank, rows.indices.contains(row), let table else { return nil }
        if !table.selectedRowIndexes.contains(row) { table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false) }
        let menu = NSMenu(); menu.autoenablesItems = false
        for (title, kind) in [("Copy selected readings", SystemActivityProcessCopyKind.readings), ("Copy process names", .names), ("Copy PIDs", .pids)] {
            guard let action = action(kind: kind) else { continue }
            let item = NSMenuItem(title: title, action: #selector(copyItem(_:)), keyEquivalent: "")
            item.target = self; item.representedObject = action; menu.addItem(item)
        }
        return menu
    }
    @objc private func copyItem(_ item: NSMenuItem) { if let action = item.representedObject as? SystemActivityProcessCopyAction { activate(action) } }
    func detach() {
        guard !isDetached else { return }
        if owns, let rank { state.viewports[rank] = viewport(); state.selections[rank] = selectedIDs }
        state.retire(owner); isDetached = true; context = UUID()
        table?.delegate = nil; table?.dataSource = nil
        if let native = table as? SystemActivityProcessTableView { native.processMenu = nil; native.copyReadings = nil; native.canCopyReadings = nil }
        table?.reloadData(); scroll?.didScroll = nil; header?.table = nil
        table = nil; scroll = nil; header = nil; rows = []; copy = { _ in }
    }
}
