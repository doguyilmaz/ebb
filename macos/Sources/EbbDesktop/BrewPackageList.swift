import AppKit
import SwiftUI

struct BrewPackageList<State: ObservableObject & BrewPackageListing>: NSViewRepresentable {
    @ObservedObject var state: State
    var insetWorkspace = false
    var revealRequest: UUID?
    var activity: BrewPackageActivity?
    func makeCoordinator() -> BrewPackageListCoordinator { BrewPackageListCoordinator(state: state) }
    func makeNSView(context: Context) -> NativeFileScrollView {
        let table = NativeFileTableView(), scroll = NativeFileScrollView()
        table.headerView = nil; table.rowHeight = 76; table.intercellSpacing = .zero
        table.focusRingType = .none; table.backgroundColor = .clear; table.gridStyleMask = []
        let column = NSTableColumn(identifier: .init("brew")); column.width = 310; column.minWidth = 240; column.resizingMask = .autoresizingMask
        table.addTableColumn(column); table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        table.delegate = context.coordinator; table.dataSource = context.coordinator
        table.setAccessibilityLabel("Homebrew packages")
        scroll.borderType = .noBorder; scroll.drawsBackground = false; scroll.automaticallyAdjustsContentInsets = false
        scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true; scroll.scrollerStyle = .overlay; scroll.verticalScroller?.controlSize = .small
        scroll.contentInsets = NSEdgeInsets(top: 2, left: 0, bottom: 10, right: 14); scroll.documentView = table
        if insetWorkspace { ScrollBottomFadeView.install(in: scroll, color: EbbTheme.nativePanel, bottomPadding: 10) }
        context.coordinator.table = table; context.coordinator.scroll = scroll
        scroll.didScroll = { [weak owner = context.coordinator] in owner?.scrolled($0) }
        context.coordinator.update(activity: activity); return scroll
    }
    func updateNSView(_ view: NativeFileScrollView, context: Context) {
        context.coordinator.update(activity: activity)
        context.coordinator.revealSelection(request: revealRequest)
    }
    static func dismantleNSView(_ view: NativeFileScrollView, coordinator: BrewPackageListCoordinator) { coordinator.detach() }
}
