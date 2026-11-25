import AppKit

final class HistoryChangesContainer: NSView {
    let table = NativeFileTableView()
    let scroll = NativeFileScrollView()
    let header = HistoryChangesHeader()
    override var isFlipped: Bool { true }

    init(coordinator: HistoryChangesCoordinator) {
        super.init(frame: .zero)
        table.headerView = nil; table.rowHeight = 58; table.intercellSpacing = .zero
        table.backgroundColor = .clear; table.gridStyleMask = []; table.focusRingType = .none
        table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        for (id, title, width) in [("folder", "Folder", 570.0), ("before", "From", 140.0), ("after", "To", 140.0), ("delta", "Change", 170.0)] {
            let column = NSTableColumn(identifier: .init(id)); column.title = title; column.width = width
            column.minWidth = id == "folder" ? 240 : width
            column.resizingMask = id == "folder" ? [.autoresizingMask] : []
            table.addTableColumn(column)
        }
        table.delegate = coordinator; table.dataSource = coordinator
        table.target = coordinator; table.doubleAction = #selector(HistoryChangesCoordinator.openSelected)
        table.contextMenuProvider = { [weak coordinator] in coordinator?.menu(row: $0) }
        table.keyHandler = { [weak coordinator] in coordinator?.handleKey($0) ?? false }
        table.setAccessibilityLabel("Changed folders in saved scans")
        scroll.borderType = .noBorder; scroll.drawsBackground = false
        scroll.automaticallyAdjustsContentInsets = false
        scroll.contentInsets = NSEdgeInsets(top: 2, left: 0, bottom: 10, right: 14)
        scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true; scroll.scrollerStyle = .overlay
        scroll.verticalScroller?.controlSize = .small
        scroll.documentView = table
        ScrollBottomFadeView.install(in: scroll, color: EbbTheme.nativePanel, bottomPadding: 10)
        scroll.didScroll = { [weak coordinator] in coordinator?.didScroll($0) }
        header.table = table; coordinator.table = table; coordinator.scroll = scroll; coordinator.header = header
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
