import AppKit

extension PackageList {
    static func makeScroll(coordinator: PackageListCoordinator) -> NativeFileScrollView {
        let table = NativeFileTableView(); let scroll = NativeFileScrollView()
        table.headerView = nil; table.rowHeight = 64; table.intercellSpacing = .zero; table.focusRingType = .none
        table.backgroundColor = .clear; table.gridStyleMask = []; table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        let column = NSTableColumn(identifier: .init("package")); column.width = 420; column.minWidth = 300; column.resizingMask = .autoresizingMask; table.addTableColumn(column)
        table.delegate = coordinator; table.dataSource = coordinator
        table.contextMenuProvider = { [weak coordinator = coordinator] in coordinator?.menu(row: $0) }
        table.setAccessibilityLabel("Packages in this scan")
        scroll.borderType = .noBorder; scroll.drawsBackground = false; scroll.automaticallyAdjustsContentInsets = false
        scroll.contentInsets = NSEdgeInsets(top: 2, left: 0, bottom: 10, right: 14)
        scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true; scroll.scrollerStyle = .overlay; scroll.verticalScroller?.controlSize = .small
        scroll.documentView = table
        scroll.didScroll = { [weak coordinator = coordinator] in coordinator?.didScroll($0) }
        coordinator.table = table; coordinator.scroll = scroll
        return scroll
    }
}
