import AppKit

final class OperationHistoryContainer: NSView {
    let table = NativeFileTableView()
    let scroll = NativeFileScrollView()
    let header = OperationHistoryHeader()
    override var isFlipped: Bool { true }
    init(coordinator: OperationHistoryCoordinator) {
        super.init(frame: .zero)
        table.headerView = nil; table.rowHeight = 64; table.intercellSpacing = .zero
        table.backgroundColor = .clear; table.gridStyleMask = []; table.focusRingType = .none
        table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        for (id, title, width) in [("item", "Item", 330.0), ("outcome", "Outcome", 165.0), ("size", "Size", 92.0), ("when", "When", 134.0)] {
            let column = NSTableColumn(identifier: .init(id)); column.title = title; column.width = width
            column.minWidth = id == "item" ? 210 : width; column.resizingMask = id == "item" ? [.autoresizingMask] : []
            table.addTableColumn(column)
        }
        table.delegate = coordinator; table.dataSource = coordinator; table.target = coordinator
        table.doubleAction = #selector(OperationHistoryCoordinator.inspectSelected)
        table.contextMenuProvider = { [weak coordinator] in coordinator?.menu(row: $0) }
        table.keyHandler = { [weak coordinator] in coordinator?.handleKey($0) ?? false }
        table.setAccessibilityLabel("Cleanup history receipts")
        scroll.borderType = .noBorder; scroll.drawsBackground = false; scroll.automaticallyAdjustsContentInsets = false
        scroll.contentInsets = NSEdgeInsets(top: 2, left: 0, bottom: 10, right: 14)
        scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true; scroll.scrollerStyle = .overlay; scroll.verticalScroller?.controlSize = .small
        scroll.documentView = table; scroll.didScroll = { [weak coordinator] in coordinator?.didScroll($0) }
        ScrollBottomFadeView.install(in: scroll, color: EbbTheme.nativePanel, bottomPadding: 10)
        header.table = table; coordinator.table = table; coordinator.scroll = scroll; coordinator.header = header
        addSubview(header); addSubview(scroll)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    override func layout() {
        super.layout()
        header.frame = CGRect(x: 0, y: 0, width: bounds.width, height: 34)
        scroll.frame = CGRect(x: 0, y: 34, width: bounds.width, height: max(0, bounds.height-34))
        header.needsLayout = true
    }
}
