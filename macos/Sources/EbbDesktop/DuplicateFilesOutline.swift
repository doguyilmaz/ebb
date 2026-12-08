import AppKit
import EbbCore
import SwiftUI

struct DuplicateFilesOutline: NSViewRepresentable {
    static let comparisonRowHeight: CGFloat = 60
    static let comparisonBottomInset: CGFloat = 6

    let groups: [DuplicateGroup]
    let choices: DuplicateChoices
    let reveal: ((String) -> Void)?
    var showsGroups = true
    var startsCollapsed = false
    var revealComparisonOnMount = false
    var comparisonCardPath: String?
    var root: String?
    var openComparison: (() -> Bool)?
    var filterHits: [String: DuplicateFilterHit] = [:]
    var supportsCopyReview = false
    var canChangeCopyReview = false
    var canChangeKeeper = true
    var copyListFilter: DuplicateCopyListFilter?

    func makeCoordinator() -> DuplicateOutlineCoordinator { DuplicateOutlineCoordinator(choices: choices) }

    func makeNSView(context: Context) -> DuplicateOutlineScrollView { Self.makeScrollView(coordinator: context.coordinator) }

    func updateNSView(_ scroll: DuplicateOutlineScrollView, context: Context) {
        context.coordinator.reveal = reveal
        context.coordinator.showsGroups = showsGroups
        context.coordinator.startsCollapsed = startsCollapsed
        context.coordinator.revealComparisonOnMount = revealComparisonOnMount
        context.coordinator.openComparison = openComparison
        context.coordinator.supportsCopyReview = supportsCopyReview
        context.coordinator.canChangeCopyReview = canChangeCopyReview
        context.coordinator.canChangeKeeper = canChangeKeeper
        context.coordinator.update(groups, root: root, filterHits: filterHits, comparisonCardPath: comparisonCardPath,
                                   copyListFilter: copyListFilter)
    }

    @available(macOS 13.0, *)
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: DuplicateOutlineScrollView, context: Context) -> CGSize? {
        // The document is virtual and scrollable. Its prior column/frame width
        // must never become the next SwiftUI proposal's minimum size.
        CGSize(width: proposal.width ?? 0, height: proposal.height ?? 0)
    }

    static func makeScrollView(coordinator: DuplicateOutlineCoordinator) -> DuplicateOutlineScrollView {
        let table = DuplicateOutlineView()
        table.headerView = nil
        table.rowHeight = 66
        table.indentationPerLevel = 14
        table.intercellSpacing = .zero
        table.backgroundColor = .clear
        table.gridStyleMask = []
        table.usesAlternatingRowBackgroundColors = false
        table.allowsMultipleSelection = false
        table.allowsColumnReordering = false
        table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        let column = NSTableColumn(identifier: .init("copy"))
        column.width = 650
        column.minWidth = 0
        column.maxWidth = 3000
        column.resizingMask = [.autoresizingMask]
        table.addTableColumn(column)
        table.outlineTableColumn = table.tableColumns.first
        table.dataSource = coordinator
        table.delegate = coordinator
        table.keepCurrent = { [weak coordinator] in coordinator?.keepCurrent() }
        table.copyCurrent = { [weak coordinator] in coordinator?.copyCurrent() }
        table.compareCurrent = { [weak coordinator] in coordinator?.compareCurrent() ?? false }
        table.contextMenuProvider = { [weak coordinator] row in coordinator?.menu(row: row) }
        table.setAccessibilityLabel("Duplicate groups and copies")
        table.setAccessibilityHelp("Expand a group to compare its files. Select a file and press Space to keep it.")
        let scroll = DuplicateOutlineScrollView()
        scroll.borderType = .noBorder
        scroll.drawsBackground = false
        scroll.automaticallyAdjustsContentInsets = false
        scroll.contentInsets = NSEdgeInsets(top: 6, left: 8, bottom: 12, right: 18)
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.verticalScroller?.controlSize = .small
        scroll.horizontalScrollElasticity = .none
        scroll.documentView = table
        scroll.bottomFade = ScrollBottomFadeView.install(in: scroll, color: EbbTheme.nativePanel) { [weak table] in
            guard let table, table.numberOfRows > 0 else { return 0 }
            return table.rect(ofRow: table.numberOfRows - 1).maxY
        }
        scroll.didScroll = { [weak coordinator] y in coordinator?.didScroll(y) }
        coordinator.table = table
        coordinator.scroll = scroll
        return scroll
    }
}
