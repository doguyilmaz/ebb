import AppKit

final class SystemActivityProcessContainer: NSView {
    let table: NSTableView
    let scroll = NativeFileScrollView()
    let header = SystemActivityProcessHeader()
    override var isFlipped: Bool { true }
    init(coordinator: SystemActivityProcessCoordinator, table: NSTableView = SystemActivityProcessTableView()) {
        self.table = table
        super.init(frame: .zero)
        table.headerView = nil; table.rowHeight = 38; table.intercellSpacing = .zero
        table.style = .plain; table.backgroundColor = .clear; table.gridStyleMask = .solidHorizontalGridLineMask
        table.gridColor = NSColor.separatorColor.withAlphaComponent(0.2); table.focusRingType = .none
        table.allowsMultipleSelection = true; table.allowsEmptySelection = true
        table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        for (id, title, width) in [("process", "Process", 500.0), ("pid", "PID", 120.0), ("cpu", "CPU", 112.0), ("memory", "Memory", 122.0)] {
            let column = NSTableColumn(identifier: .init(id)); column.title = title; column.width = width
            column.minWidth = id == "process" ? 180 : width; column.resizingMask = id == "process" ? [.autoresizingMask] : []
            table.addTableColumn(column)
        }
        table.dataSource = coordinator; table.delegate = coordinator
        if let native = table as? SystemActivityProcessTableView {
            native.processMenu = { [weak coordinator] in coordinator?.menu(row: $0) }
            native.copyReadings = { [weak coordinator] in coordinator?.copySelected(nil) }
            native.canCopyReadings = { [weak coordinator] in coordinator?.canCopy == true }
        }
        scroll.borderType = .noBorder; scroll.drawsBackground = false; scroll.automaticallyAdjustsContentInsets = false
        scroll.contentInsets = NSEdgeInsets(top: 0, left: 0, bottom: 8, right: 10)
        scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true; scroll.scrollerStyle = .overlay
        scroll.verticalScroller?.controlSize = .small; scroll.documentView = table
        ScrollBottomFadeView.install(in: scroll, color: EbbTheme.nativePanel, bottomPadding: 8)
        scroll.didScroll = { [weak coordinator] in coordinator?.didScroll($0) }
        header.table = table
        coordinator.table = table; coordinator.scroll = scroll; coordinator.header = header
        addSubview(header); addSubview(scroll)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    override func layout() {
        super.layout()
        header.frame = CGRect(x: 0, y: 0, width: bounds.width, height: 34)
        scroll.frame = CGRect(x: 0, y: 34, width: bounds.width, height: max(0, bounds.height - 34))
        header.needsLayout = true
    }
}
