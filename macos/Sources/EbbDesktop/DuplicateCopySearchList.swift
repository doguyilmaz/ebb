import AppKit
import SwiftUI

struct DuplicateCopySearchList: NSViewRepresentable {
    let rows: DuplicateCopySearchRows
    let root: String?
    @Binding var selection: Int
    let choose: (DuplicateCopySearchRows, Int) -> Void
    let cancel: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let table = PaletteTableView()
        let column = NSTableColumn(identifier: .init("copy"))
        column.width = 356
        table.addTableColumn(column)
        table.headerView = nil
        table.rowHeight = 54
        table.intercellSpacing = .zero
        table.backgroundColor = .clear
        table.focusRingType = .none
        table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        table.dataSource = context.coordinator
        table.delegate = context.coordinator
        table.target = context.coordinator
        table.action = #selector(Coordinator.clicked(_:))
        table.chooseCurrent = { [weak coordinator = context.coordinator, weak table] in
            if let table, table.isEnabled, let input = coordinator?.input { input.choose(input.rows, table.selectedRow) }
        }
        table.cancel = { [weak coordinator = context.coordinator] in coordinator?.input.cancel() }
        table.setAccessibilityLabel("Comparison copies")
        let scroll = NativeFileScrollView()
        scroll.borderType = .noBorder
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.verticalScroller?.controlSize = .small
        scroll.documentView = table
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let table = scroll.documentView as? PaletteTableView else { return }
        let coordinator = context.coordinator
        let changed = coordinator.input.rows !== rows
        coordinator.updating = true
        defer { coordinator.updating = false }
        coordinator.input = self
        table.isEnabled = context.environment.isEnabled
        if changed { table.reloadData() }
        let row = rows.copy(at: selection) == nil ? -1 : selection
        if table.selectedRow != row || changed {
            if row < 0 { table.deselectAll(nil) }
            else {
                table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
                if table.visibleRect.height > 0 {
                    (scroll as? NativeFileScrollView)?.cancelRestoration()
                    table.scrollRowToVisible(row)
                } else {
                    (scroll as? NativeFileScrollView)?.restore(to: table.rect(ofRow: row).minY)
                }
            }
        }
    }

    @MainActor final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
        var input: DuplicateCopySearchList
        var updating = false
        init(_ input: DuplicateCopySearchList) { self.input = input }

        func numberOfRows(in tableView: NSTableView) -> Int { input.rows.count }

        func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
            guard let copy = input.rows.copy(at: row) else { return nil }
            let identifier = NSUserInterfaceItemIdentifier("comparisonCopy")
            let cell = tableView.makeView(withIdentifier: identifier, owner: self) as? PaletteResultCell ?? PaletteResultCell()
            cell.identifier = identifier
            let path = copy.path as NSString
            let folder = DiskFormat.parentLocation(copy.path, relativeTo: input.root)
            let sameName = path.lastPathComponent == input.rows.keeperName
            cell.name.stringValue = sameName ? folder : path.lastPathComponent
            cell.name.lineBreakMode = .byTruncatingMiddle
            cell.detail.stringValue = sameName ? path.lastPathComponent : folder
            cell.detail.lineBreakMode = .byTruncatingMiddle
            cell.size.isHidden = true
            cell.shortcut.isHidden = true
            cell.symbol.image = NSImage(systemSymbolName: DuplicateFileCategory.category(path: copy.path).symbol, accessibilityDescription: nil)
            cell.symbol.contentTintColor = EbbTheme.nativeTide
            cell.toolTip = copy.path
            cell.setAccessibilityElement(true)
            cell.setAccessibilityRole(.staticText)
            cell.setAccessibilityLabel(copy.path)
            return cell
        }

        func tableViewSelectionDidChange(_ notification: Notification) {
            guard !updating, let table = notification.object as? NSTableView, table.isEnabled,
                  input.rows.copy(at: table.selectedRow) != nil else { return }
            input.selection = table.selectedRow
        }

        @objc func clicked(_ table: NSTableView) {
            guard table.isEnabled, table.clickedRow >= 0 else { return }
            input.choose(input.rows, table.clickedRow)
        }
    }
}
