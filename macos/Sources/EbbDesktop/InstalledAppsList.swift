import AppKit
import EbbCore
import SwiftUI

struct InstalledAppsList: NSViewRepresentable {
    let listing: InstalledAppsListing
    let running: Set<String>
    @Binding var selection: String?

    func makeCoordinator() -> InstalledAppsListCoordinator { InstalledAppsListCoordinator(selection: $selection) }

    func makeNSView(context: Context) -> NSScrollView {
        Self.makeScroll(coordinator: context.coordinator)
    }

    static func makeScroll(coordinator: InstalledAppsListCoordinator, table: NSTableView = NativeFileTableView()) -> NSScrollView {
        table.headerView = nil
        table.rowHeight = 66
        table.intercellSpacing = .zero
        table.backgroundColor = .clear
        table.gridStyleMask = []
        table.focusRingType = .none
        table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("app"))
        column.resizingMask = [.autoresizingMask]
        table.addTableColumn(column)
        table.dataSource = coordinator
        table.delegate = coordinator
        table.setAccessibilityLabel("Installed applications")
        let scroll = NativeFileScrollView()
        scroll.borderType = .noBorder
        scroll.drawsBackground = false
        scroll.automaticallyAdjustsContentInsets = false
        scroll.contentInsets = NSEdgeInsets(top: 2, left: 0, bottom: 12, right: 10)
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.verticalScroller?.controlSize = .small
        scroll.documentView = table
        coordinator.table = table
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard !context.coordinator.isDetached else { return }
        context.coordinator.selection = $selection
        context.coordinator.setInteractive(context.environment.isEnabled)
        context.coordinator.update(listing: listing, running: running)
    }
    static func dismantleNSView(_ scroll: NSScrollView, coordinator: InstalledAppsListCoordinator) { coordinator.detach() }
}
