import AppKit
import EbbCore
import SwiftUI

struct NativeFileTable: NSViewRepresentable {
    let items: [FileItem]
    let state: ExploreState
    let contextKey: String
    let basePath: String
    let showsFileCount: Bool
    @Binding var selection: Set<String>
    let open: (String) -> Void
    let inspect: (String) -> Void
    let reveal: (String) -> Void

    func makeCoordinator() -> NativeFileTableCoordinator { NativeFileTableCoordinator(state: state, selection: $selection) }

    func makeNSView(context: Context) -> NativeFileTableContainer {
        let table = NativeFileTableView()
        let container = NativeFileTableContainer()
        let header = container.header
        header.table = table
        header.setAccessibilityRole(.group)
        header.setAccessibilityLabel("File columns")
        header.onSort = { [weak coordinator = context.coordinator, weak table] column in
            if let table { coordinator?.tableView(table, didClick: column) }
        }
        table.headerView = nil
        table.rowHeight = 58
        table.intercellSpacing = NSSize(width: 8, height: 0)
        table.backgroundColor = .clear
        table.usesAlternatingRowBackgroundColors = false
        table.gridStyleMask = []
        table.allowsMultipleSelection = true
        table.allowsColumnReordering = false
        table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        table.autoresizingMask = [.width]
        for (key, title, width) in [("name", "Name", CGFloat(420)), ("size", "Size", 120), ("files", "Files", 100), ("modified", "Modified", 145), ("finder", "", 40)] {
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(key))
            column.title = title
            if key != "finder" { column.sortDescriptorPrototype = NSSortDescriptor(key: key, ascending: key == "name") }
            column.width = width
            column.minWidth = key == "name" ? 220 : width
            column.maxWidth = key == "name" ? 2000 : width
            column.resizingMask = key == "name" ? [.autoresizingMask, .userResizingMask] : []
            table.addTableColumn(column)
        }
        table.delegate = context.coordinator
        table.dataSource = context.coordinator
        table.target = context.coordinator
        table.doubleAction = #selector(NativeFileTableCoordinator.openRow(_:))
        table.contextMenuProvider = { [weak coordinator = context.coordinator] row in coordinator?.menu(row: row) }
        let scroll = container.scroll
        scroll.automaticallyAdjustsContentInsets = false
        scroll.contentInsets = NSEdgeInsets(top: 0, left: 10, bottom: 0, right: 18)
        scroll.borderType = .noBorder
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.verticalScroller?.controlSize = .small
        scroll.documentView = table
        context.coordinator.table = table
        context.coordinator.header = header
        context.coordinator.scroll = scroll
        scroll.didScroll = { [weak coordinator = context.coordinator] y in coordinator?.didScroll(y) }
        return container
    }

    func updateNSView(_ container: NativeFileTableContainer, context: Context) {
        context.coordinator.basePath = basePath
        context.coordinator.table?.tableColumn(withIdentifier: NSUserInterfaceItemIdentifier("files"))?.isHidden = !showsFileCount
        context.coordinator.selection = $selection
        context.coordinator.open = open
        context.coordinator.inspect = inspect
        context.coordinator.reveal = reveal
        context.coordinator.update(items: items, key: contextKey)
    }
}
