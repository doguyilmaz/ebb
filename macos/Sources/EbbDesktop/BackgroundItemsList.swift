import AppKit
import EbbRuntime
import SwiftUI

struct BackgroundItemsList: NSViewRepresentable {
    @ObservedObject var state: BackgroundItemsState
    let reveal: (String) -> Void
    func makeCoordinator() -> BackgroundItemsListCoordinator { BackgroundItemsListCoordinator(state: state) }
    func makeNSView(context: Context) -> NativeFileScrollView {
        let table = NativeFileTableView(), scroll = NativeFileScrollView()
        table.headerView = nil; table.rowHeight = 76; table.intercellSpacing = .zero; table.backgroundColor = .clear
        table.focusRingType = .none; table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("background-item")); column.resizingMask = [.autoresizingMask]
        table.addTableColumn(column); table.dataSource = context.coordinator; table.delegate = context.coordinator
        table.setAccessibilityLabel("Background helper configurations")
        let menu = NSMenu(); menu.delegate = context.coordinator; table.menu = menu
        scroll.borderType = .noBorder; scroll.drawsBackground = false; scroll.automaticallyAdjustsContentInsets = false
        scroll.contentInsets = NSEdgeInsets(top: 2, left: 0, bottom: 10, right: 14); scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true; scroll.scrollerStyle = .overlay; scroll.verticalScroller?.controlSize = .small; scroll.documentView = table
        context.coordinator.table = table; context.coordinator.scroll = scroll
        scroll.didScroll = { [weak coordinator = context.coordinator] in coordinator?.scrolled($0) }
        context.coordinator.update(items: state.listing, reveal: reveal); return scroll
    }
    func updateNSView(_ scroll: NativeFileScrollView, context: Context) { context.coordinator.update(items: state.listing, reveal: reveal) }
    static func dismantleNSView(_ scroll: NativeFileScrollView, coordinator: BackgroundItemsListCoordinator) { coordinator.detach(); scroll.documentView = nil }
}
