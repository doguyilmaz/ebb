import AppKit

extension NativeFileTable {
    @MainActor
    static func makeContainer(coordinator: NativeFileTableCoordinator) -> NativeFileTableContainer {
        let table = NativeFileTableView()
        let container = NativeFileTableContainer()
        let header = container.header
        header.table = table
        header.setAccessibilityRole(.group)
        header.setAccessibilityLabel("File columns")
        header.onSort = { [weak coordinator, weak table] column in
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
        let columns: [(String, String, CGFloat)] = [
            ("name", "Name", 420), ("size", "Size", 120), ("files", "Files", 100),
            ("modified", "Modified", 145), ("open", "", 34), ("finder", "", 40),
        ]
        for (key, title, width) in columns {
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(key))
            column.title = title
            if !title.isEmpty { column.sortDescriptorPrototype = NSSortDescriptor(key: key, ascending: key == "name") }
            column.width = width
            column.minWidth = key == "name" ? 220 : width
            column.maxWidth = key == "name" ? 2000 : width
            column.resizingMask = key == "name" ? [.autoresizingMask, .userResizingMask] : []
            table.addTableColumn(column)
        }
        table.delegate = coordinator
        table.dataSource = coordinator
        table.target = coordinator
        table.doubleAction = #selector(NativeFileTableCoordinator.openRow(_:))
        table.contextMenuProvider = { [weak coordinator] row in coordinator?.menu(row: row) }
        table.keyHandler = { [weak coordinator] event in coordinator?.handleKey(event) ?? false }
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
        coordinator.table = table
        coordinator.header = header
        coordinator.scroll = scroll
        scroll.didScroll = { [weak coordinator] y in coordinator?.didScroll(y) }
        return container
    }
}
