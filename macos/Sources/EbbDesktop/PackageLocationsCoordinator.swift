import AppKit

@MainActor
final class PackageLocationsCoordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    let state: PackageBrowserState
    weak var table: NativeFileTableView?
    weak var scroll: NativeFileScrollView?
    var open: (String) -> Void = { _ in }
    var reveal: (String) -> Void = { _ in }
    var copy: (String) -> Void = { NSPasteboard.general.clearContents(); NSPasteboard.general.setString($0, forType: .string) }
    private var paths: [String] = []
    private var entryID: String?
    private var updating = false
    private var interactive = true
    private(set) var isDetached = false
    private(set) var generation = UUID()
    init(state: PackageBrowserState) { self.state = state }
    func update() {
        guard !isDetached else { return }
        let entry = state.selected
        if entryID != entry?.id || paths != entry?.projects ?? [] {
            let position = entryID == entry?.id ? scroll?.retainedPosition ?? 0 : 0
            paths = entry?.projects ?? []; entryID = entry?.id; generation = UUID(); updating = true
            table?.reloadData(); scroll?.restore(to: position); updating = false
        }
        let selection = paths.firstIndex { $0 == state.selectedProject }.map { IndexSet(integer: $0) } ?? []
        if table?.selectedRowIndexes != selection { updating = true; table?.selectRowIndexes(selection, byExtendingSelection: false); updating = false }
    }
    func setInteractive(_ value: Bool) { if interactive != value && !isDetached { interactive = value; generation = UUID(); table?.isEnabled = value } }
    func numberOfRows(in tableView: NSTableView) -> Int { paths.count }
    func selectionShouldChange(in tableView: NSTableView) -> Bool { interactive && !isDetached }
    func tableViewSelectionDidChange(_ notification: Notification) {
        guard interactive, !isDetached, !updating, let row = table?.selectedRow else { return }
        state.selectedProject = paths.indices.contains(row) ? paths[row] : nil
    }
    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? { NativeFileRowView() }
    func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        guard paths.indices.contains(row), let id = column?.identifier else { return nil }
        let cell = tableView.makeView(withIdentifier: id, owner: self) as? PackageLocationCell ?? PackageLocationCell()
        cell.identifier = id; cell.configure(paths[row]); return cell
    }
    func action(row: Int) -> PackageLocationAction? {
        guard interactive, !isDetached, paths.indices.contains(row) else { return nil }
        return .init(generation: generation, path: paths[row])
    }
    func location(for action: PackageLocationAction) -> String? {
        guard interactive, !isDetached, generation == action.generation, paths.contains(action.path) else { return nil }
        return action.path
    }
    @objc func openSelected() { if let row = table?.selectedRow, let action = action(row: row), let path = location(for: action) { open(path) } }
    func handleKey(_ event: NSEvent) -> Bool {
        guard interactive, !isDetached, event.keyCode == 36 else { return false }
        openSelected(); return true
    }
    func menu(row: Int) -> NSMenu? {
        guard let action = action(row: row) else { return nil }
        let menu = NSMenu()
        for (title, selector) in [("Open in Explorer", #selector(openLocation(_:))), ("Show in Finder", #selector(revealLocation(_:))), ("Copy path", #selector(copyLocation(_:)))] {
            let item = NSMenuItem(title: title, action: selector, keyEquivalent: ""); item.target = self; item.representedObject = action; menu.addItem(item)
        }
        return menu
    }
    @objc private func openLocation(_ item: NSMenuItem) { if let action = item.representedObject as? PackageLocationAction, let path = location(for: action) { open(path) } }
    @objc private func revealLocation(_ item: NSMenuItem) { if let action = item.representedObject as? PackageLocationAction, let path = location(for: action) { reveal(path) } }
    @objc private func copyLocation(_ item: NSMenuItem) { if let action = item.representedObject as? PackageLocationAction, let path = location(for: action) { copy(path) } }
    func detach() {
        guard !isDetached else { return }
        isDetached = true; generation = UUID()
        table?.delegate = nil; table?.dataSource = nil; table?.target = nil; table?.doubleAction = nil
        table?.contextMenuProvider = nil; table?.keyHandler = nil; table?.reloadData()
        table = nil; scroll = nil; paths = []; open = { _ in }; reveal = { _ in }; copy = { _ in }
    }
}
