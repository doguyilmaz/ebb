import AppKit
import EbbRuntime
import SwiftUI

struct BackgroundItemsList: NSViewRepresentable {
    let items: [BackgroundItem]
    let reveal: (String) -> Void
    func makeCoordinator() -> BackgroundItemsListCoordinator { BackgroundItemsListCoordinator() }
    func makeNSView(context: Context) -> NSScrollView {
        let table = NSTableView()
        table.headerView = nil
        table.rowHeight = 76
        table.intercellSpacing = .zero
        table.backgroundColor = .clear
        table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("background-item"))
        column.resizingMask = [.autoresizingMask]
        table.addTableColumn(column)
        table.dataSource = context.coordinator
        table.delegate = context.coordinator
        table.setAccessibilityLabel("Background item configurations")
        let scroll = NSScrollView()
        scroll.borderType = .noBorder
        scroll.drawsBackground = false
        scroll.automaticallyAdjustsContentInsets = false
        scroll.contentInsets = NSEdgeInsets(top: 6, left: 4, bottom: 12, right: 10)
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.verticalScroller?.controlSize = .small
        scroll.documentView = table
        context.coordinator.table = table
        return scroll
    }
    func updateNSView(_ scroll: NSScrollView, context: Context) { context.coordinator.update(items: items, reveal: reveal) }
    static func dismantleNSView(_ scroll: NSScrollView, coordinator: BackgroundItemsListCoordinator) {
        coordinator.table?.delegate = nil
        coordinator.table?.dataSource = nil
        scroll.documentView = nil
        coordinator.detach()
    }
}
