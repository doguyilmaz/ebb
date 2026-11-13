import AppKit
import SwiftUI

struct AppFilesOutline: NSViewRepresentable {
    let inventory: AppFileInventory
    @Binding var selection: Set<String>
    let reveal: (String) -> Void

    func makeCoordinator() -> AppFilesOutlineCoordinator { AppFilesOutlineCoordinator(selection: $selection) }

    func makeNSView(context: Context) -> NSScrollView {
        let table = AppFilesOutlineView()
        table.headerView = nil
        table.rowHeight = 58
        table.indentationPerLevel = 16
        table.intercellSpacing = NSSize(width: 8, height: 0)
        table.backgroundColor = .clear
        table.gridStyleMask = []
        table.allowsMultipleSelection = false
        table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        for (key, width) in [("name", CGFloat(450)), ("size", 100), ("finder", 34)] {
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(key))
            column.width = width
            column.minWidth = key == "name" ? 180 : width
            column.maxWidth = key == "name" ? 2000 : width
            column.resizingMask = key == "name" ? [.autoresizingMask] : []
            table.addTableColumn(column)
        }
        table.outlineTableColumn = table.tableColumns.first
        table.dataSource = context.coordinator
        table.delegate = context.coordinator
        table.toggleCurrent = { [weak coordinator = context.coordinator] in coordinator?.toggleCurrent() }
        table.copyCurrent = { [weak coordinator = context.coordinator] in coordinator?.copyCurrent() }
        table.contextMenuProvider = { [weak coordinator = context.coordinator] row in coordinator?.menu(row: row) }
        table.setAccessibilityLabel("Application and related files")
        let scroll = NSScrollView()
        scroll.borderType = .noBorder
        scroll.drawsBackground = false
        scroll.automaticallyAdjustsContentInsets = false
        scroll.contentInsets = NSEdgeInsets(top: 4, left: 8, bottom: 12, right: 18)
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.verticalScroller?.controlSize = .small
        scroll.documentView = table
        context.coordinator.table = table
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.selection = $selection
        context.coordinator.reveal = reveal
        context.coordinator.update(inventory)
    }
}
