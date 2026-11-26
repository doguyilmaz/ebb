import AppKit
import SwiftUI

struct CleanupOutline: NSViewRepresentable {
    let groups: [CleanupGroup]
    let highlightedKey: String?
    let scope: CleanupReviewScope
    @Binding var selection: Set<String>
    @Binding var expanded: Set<String>
    let canChangeSelection: () -> Bool
    let inspect: (String) -> Void
    let showLocations: () -> Void
    var sourceUnavailable = false

    func makeCoordinator() -> CleanupOutlineCoordinator { CleanupOutlineCoordinator(selection: $selection, expanded: $expanded) }
    func makeNSView(context: Context) -> NativeFileScrollView { Self.makeScrollView(coordinator: context.coordinator) }

    static func makeScrollView(coordinator: CleanupOutlineCoordinator) -> NativeFileScrollView {
        let table = CleanupOutlineView()
        table.headerView = nil
        table.rowHeight = 60
        table.indentationPerLevel = 14
        table.intercellSpacing = NSSize(width: 6, height: 0)
        table.backgroundColor = .clear
        table.focusRingType = .none
        table.gridStyleMask = []
        table.allowsMultipleSelection = false
        table.allowsColumnReordering = false
        table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        for (key, width) in [("name", CGFloat(300)), ("size", 92)] {
            let column = NSTableColumn(identifier: .init(key))
            column.width = width
            column.minWidth = key == "name" ? 180 : width
            column.maxWidth = key == "name" ? 3000 : width
            column.resizingMask = key == "name" ? [.autoresizingMask] : []
            table.addTableColumn(column)
        }
        table.outlineTableColumn = table.tableColumns.first
        table.delegate = coordinator; table.dataSource = coordinator
        table.target = coordinator; table.doubleAction = #selector(CleanupOutlineCoordinator.openLocations(_:))
        table.toggleCurrent = { [weak coordinator] in coordinator?.toggleCurrent() }
        table.contextMenuProvider = { [weak coordinator] row in coordinator?.menu(row: row) }
        table.setAccessibilityLabel("Cleanup categories and items")
        table.setAccessibilityHelp("Select a row for details. Space toggles its review checkbox. Double-click an item for its locations.")
        let scroll = NativeFileScrollView()
        scroll.borderType = .noBorder; scroll.drawsBackground = false
        scroll.automaticallyAdjustsContentInsets = false
        scroll.contentInsets = NSEdgeInsets(top: 8, left: 7, bottom: 12, right: 16)
        scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay; scroll.verticalScroller?.controlSize = .small
        scroll.documentView = table
        coordinator.table = table; coordinator.scroll = scroll
        return scroll
    }

    func updateNSView(_ scroll: NativeFileScrollView, context: Context) {
        let owner = context.coordinator
        guard !owner.isDetached else { return }
        owner.selection = $selection; owner.expanded = $expanded
        owner.canChangeSelection = canChangeSelection
        owner.sourceUnavailable = sourceUnavailable
        owner.inspect = inspect; owner.showLocations = showLocations
        owner.update(groups, highlightedKey: highlightedKey, scope: scope)
    }
    static func dismantleNSView(_ scroll: NativeFileScrollView, coordinator: CleanupOutlineCoordinator) {
        coordinator.detach(); scroll.documentView = nil
    }
}
