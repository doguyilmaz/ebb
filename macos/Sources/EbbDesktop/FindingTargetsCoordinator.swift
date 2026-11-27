import AppKit
import EbbCore

@MainActor
final class FindingTargetsCoordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    weak var table: NativeFileTableView?
    weak var scroll: NativeFileScrollView?
    var reveal: ((String) -> Void)?
    private var targets: [Target] = []
    private var contextKey: String?
    private var viewport: FindingLocationViewport?
    private var reloading = false
    private(set) var isDetached = false
    private(set) var hasSnapshot = false
    private var interactive = true

    func setInteractive(_ value: Bool) {
        guard !isDetached else { return }
        interactive = value
        table?.isEnabled = value
        if let table {
            let range = table.rows(in: table.visibleRect)
            if range.location != NSNotFound { for row in range.location..<range.upperBound {
                if let cell = table.view(atColumn: 2, row: row, makeIfNecessary: false) as? FindingRevealCell {
                    cell.button.isEnabled = value && reveal != nil && (cell.path as NSString?)?.isAbsolutePath == true
                }
            } }
        }
    }

    func update(_ targets: [Target], key: String, viewport: FindingLocationViewport? = nil) {
        guard !isDetached, let table else { return }
        let activeViewport = interactive ? viewport : nil
        let sameContext = key == contextKey && self.viewport === activeViewport
        guard targets != self.targets || !sameContext else { return }

        let position = sameContext ? tablePosition(table) : activeViewport?.position(for: key) ?? .init()
        reloading = true
        self.viewport = activeViewport
        activeViewport?.owner = self
        self.targets = targets
        contextKey = key
        hasSnapshot = true
        table.reloadData()
        if let selected = position.selectedPath, let row = targets.firstIndex(where: { $0.path == selected }) {
            table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        } else {
            table.deselectAll(nil)
        }
        scroll?.restore(to: position.offset)
        reloading = false
        recordViewport()
    }

    private func tablePosition(_ table: NSTableView) -> FindingLocationViewport.Position {
        let row = table.selectedRow
        return .init(offset: scroll?.retainedPosition ?? 0,
                     selectedPath: targets.indices.contains(row) ? targets[row].path : nil)
    }

    func recordViewport() {
        guard !isDetached, interactive, !reloading, let viewport, let contextKey, let table else { return }
        viewport.record(tablePosition(table), key: contextKey, from: self)
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        recordViewport()
    }
    func numberOfRows(in tableView: NSTableView) -> Int { targets.count }
    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? { NativeFileRowView() }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard targets.indices.contains(row), let id = tableColumn?.identifier else { return nil }
        let target = targets[row]
        if id.rawValue == "name" {
            let cell = tableView.makeView(withIdentifier: id, owner: self) as? FindingLocationCell ?? FindingLocationCell()
            cell.identifier = id
            cell.name.stringValue = target.cleanupLocationName
            cell.name.textColor = .labelColor
            cell.location.stringValue = target.path
            cell.location.textColor = .secondaryLabelColor
            let protection = target.cleanupProtection
            cell.protection.stringValue = protection?.reason ?? ""
            cell.protection.isHidden = protection == nil
            cell.protection.setAccessibilityLabel(protection?.title)
            cell.protection.toolTip = protection?.explanation
            cell.toolTip = protection.map { target.path + "\n" + $0.explanation } ?? target.path
            cell.needsLayout = true
            return cell
        }
        if id.rawValue == "finder" {
            let cell = tableView.makeView(withIdentifier: id, owner: self) as? FindingRevealCell ?? FindingRevealCell()
            cell.identifier = id
            cell.path = target.path
            cell.button.target = self; cell.button.action = #selector(revealButton(_:))
            cell.button.isEnabled = interactive && reveal != nil && (target.path as NSString).isAbsolutePath
            cell.button.setAccessibilityLabel("Show \(target.cleanupLocationName) in Finder")
            return cell
        }
        let cell = tableView.makeView(withIdentifier: id, owner: self) as? NativeFileValueCell ?? NativeFileValueCell()
        cell.identifier = id; cell.value.stringValue = DiskFormat.bytes(target.bytes)
        cell.value.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        cell.value.alignment = .right; cell.value.textColor = .secondaryLabelColor
        return cell
    }
    func menu(row: Int) -> NSMenu? {
        guard !isDetached, interactive, targets.indices.contains(row) else { return nil }
        let menu = NSMenu()
        let copy = NSMenuItem(title: "Copy location", action: #selector(copyLocation(_:)), keyEquivalent: "")
        copy.representedObject = targets[row].path; copy.target = self; menu.addItem(copy)
        if reveal != nil, (targets[row].path as NSString).isAbsolutePath {
            let item = NSMenuItem(title: "Show in Finder", action: #selector(revealLocation(_:)), keyEquivalent: "")
            item.representedObject = targets[row].path; item.target = self; menu.addItem(item)
        }
        if let protection = targets[row].cleanupProtection {
            menu.addItem(.separator())
            menu.addItem(NSMenuItem(title: protection.title, action: nil, keyEquivalent: ""))
        }
        return menu
    }
    func copyCurrent() {
        guard !isDetached, interactive, let row = table?.selectedRow, targets.indices.contains(row) else { return }
        copy(targets[row].path)
    }
    private func copy(_ path: String) { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(path, forType: .string) }
    @objc private func copyLocation(_ item: NSMenuItem) {
        if let path = item.representedObject as? String, isCurrentLocation(path) { copy(path) }
    }
    @objc private func revealLocation(_ item: NSMenuItem) { if let path = item.representedObject as? String { show(path: path) } }
    @objc private func revealButton(_ sender: NSButton) {
        if let path = (sender.superview as? FindingRevealCell)?.path { show(path: path) }
    }
    @objc func revealCurrent(_ sender: Any?) { if let row = table?.selectedRow { show(row: row) } }
    private func show(row: Int) { if targets.indices.contains(row) { show(path: targets[row].path) } }
    private func show(path: String) { if (path as NSString).isAbsolutePath, isCurrentLocation(path) { reveal?(path) } }
    private func isCurrentLocation(_ path: String) -> Bool {
        !isDetached && interactive && targets.contains { $0.path == path }
    }

    func detach() {
        guard !isDetached else { return }
        isDetached = true
        if let table {
            let range = table.rows(in: table.visibleRect)
            if range.location != NSNotFound { for row in range.location..<range.upperBound {
                if let cell = table.view(atColumn: 2, row: row, makeIfNecessary: false) as? FindingRevealCell { cell.path = nil; cell.button.target = nil; cell.button.action = nil }
            }
            }
            table.contextMenuProvider = nil; table.keyHandler = nil
            table.target = nil; table.doubleAction = nil; table.dataSource = nil; table.delegate = nil; table.reloadData()
        }
        scroll?.didScroll = nil
        viewport = nil
        table = nil; scroll = nil; targets = []; contextKey = nil; hasSnapshot = false; reveal = nil
    }
}
