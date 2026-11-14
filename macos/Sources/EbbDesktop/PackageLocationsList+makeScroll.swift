import AppKit

extension PackageLocationsList {
    static func makeScroll(coordinator: PackageLocationsCoordinator) -> NativeFileScrollView {
        let table = NativeFileTableView(); let scroll = NativeFileScrollView()
        table.headerView = nil; table.rowHeight = 58; table.intercellSpacing = .zero; table.focusRingType = .none
        table.backgroundColor = .clear; table.gridStyleMask = []; table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        let column = NSTableColumn(identifier: .init("location")); column.width = 460; column.minWidth = 220; column.resizingMask = .autoresizingMask; table.addTableColumn(column)
        table.delegate = coordinator; table.dataSource = coordinator; table.target = coordinator
        table.doubleAction = #selector(PackageLocationsCoordinator.openSelected)
        table.contextMenuProvider = { [weak coordinator = coordinator] in coordinator?.menu(row: $0) }
        table.keyHandler = { [weak coordinator = coordinator] in coordinator?.handleKey($0) ?? false }
        table.setAccessibilityLabel("Project locations for the selected package")
        scroll.borderType = .noBorder; scroll.drawsBackground = false; scroll.automaticallyAdjustsContentInsets = false
        scroll.contentInsets = NSEdgeInsets(top: 2, left: 0, bottom: 8, right: 14)
        scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true; scroll.scrollerStyle = .overlay; scroll.verticalScroller?.controlSize = .small
        scroll.documentView = table; coordinator.table = table; coordinator.scroll = scroll
        return scroll
    }
}
