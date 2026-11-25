import AppKit
import SwiftUI

struct AppFilesOutline: NSViewRepresentable {
    let inventory: AppFileInventory
    @Binding var selection: Set<String>
    let reveal: (String) -> Void
    var selectionEnabled = true
    var filter = AppFileFilter()
    var covered = false
    var inspect: (AppFileEvidenceRoute) -> Void = { _ in }

    func makeCoordinator() -> AppFilesOutlineCoordinator { AppFilesOutlineCoordinator(selection: $selection) }

    func makeNSView(context: Context) -> NSScrollView {
        Self.makeScrollView(coordinator: context.coordinator)
    }

    static func makeScrollView(coordinator: AppFilesOutlineCoordinator) -> NSScrollView {
        let table = AppFilesOutlineView()
        table.headerView = nil
        table.rowHeight = 58
        table.indentationPerLevel = 16
        table.intercellSpacing = NSSize(width: 8, height: 0)
        table.backgroundColor = .clear
        table.gridStyleMask = []
        table.allowsMultipleSelection = false
        table.style = .plain
        table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        for (key, width) in [("name", CGFloat(450)), ("size", 96), ("details", 28), ("finder", 34)] {
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(key))
            column.width = width
            column.minWidth = key == "name" ? 180 : width
            column.maxWidth = key == "name" ? 2000 : width
            column.resizingMask = key == "name" ? [.autoresizingMask] : []
            table.addTableColumn(column)
        }
        table.outlineTableColumn = table.tableColumns.first
        table.dataSource = coordinator
        table.delegate = coordinator
        table.toggleCurrent = { [weak coordinator] in coordinator?.toggleCurrent() }
        table.copyCurrent = { [weak coordinator] in coordinator?.copyCurrent() }
        table.inspectCurrent = { [weak coordinator] in coordinator?.inspectCurrent() }
        table.contextMenuProvider = { [weak coordinator] row in coordinator?.menu(row: row) }
        table.setAccessibilityLabel("Application and related files")
        let scroll = NativeFileScrollView()
        scroll.borderType = .noBorder
        scroll.drawsBackground = false
        scroll.automaticallyAdjustsContentInsets = false
        scroll.contentInsets = NSEdgeInsets(top: 4, left: 8, bottom: 12, right: 18)
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.verticalScroller?.controlSize = .small
        scroll.documentView = table
        coordinator.table = table
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard !context.coordinator.isDetached else { return }
        context.coordinator.selection = $selection
        context.coordinator.reveal = reveal
        context.coordinator.inspect = inspect
        context.coordinator.selectionEnabled = selectionEnabled && context.environment.isEnabled
        scroll.isHidden = covered
        context.coordinator.update(inventory, filter: filter)
        if !covered { context.coordinator.restoreListFocusIfNeeded() }
    }

    static func dismantleNSView(_ scroll: NSScrollView, coordinator: AppFilesOutlineCoordinator) {
        coordinator.dismantle()
        (scroll as? NativeFileScrollView)?.cancelRestoration()
        scroll.documentView = nil
    }
}
