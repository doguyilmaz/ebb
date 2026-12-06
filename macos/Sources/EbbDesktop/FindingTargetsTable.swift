import AppKit
import EbbCore
import SwiftUI

struct FindingTargetsTable: NSViewRepresentable {
    let targets: [Target]
    let contextKey: String
    let reveal: ((String) -> Void)?
    var isUpdating = false
    var viewport: FindingLocationViewport?
    func makeCoordinator() -> FindingTargetsCoordinator { FindingTargetsCoordinator() }
    func makeNSView(context: Context) -> NativeFileScrollView { Self.makeScrollView(coordinator: context.coordinator) }

    static func makeScrollView(coordinator: FindingTargetsCoordinator) -> NativeFileScrollView {
        let table = NativeFileTableView()
        table.headerView = nil; table.rowHeight = 54
        table.backgroundColor = .clear; table.focusRingType = .none
        table.intercellSpacing = NSSize(width: 6, height: 0)
        table.gridStyleMask = []; table.usesAlternatingRowBackgroundColors = false
        table.allowsMultipleSelection = false; table.allowsColumnReordering = false
        table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        for (key, width) in [("name", CGFloat(400)), ("size", 90), ("finder", 28)] {
            let column = NSTableColumn(identifier: .init(key))
            column.width = width; column.minWidth = key == "name" ? 180 : width
            column.maxWidth = key == "name" ? 3000 : width
            column.resizingMask = key == "name" ? [.autoresizingMask] : []
            table.addTableColumn(column)
        }
        table.delegate = coordinator; table.dataSource = coordinator
        table.target = coordinator; table.doubleAction = #selector(FindingTargetsCoordinator.revealCurrent(_:))
        table.contextMenuProvider = { [weak coordinator] row in coordinator?.menu(row: row) }
        table.keyHandler = { [weak coordinator] event in
            guard event.charactersIgnoringModifiers == "c", event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command else { return false }
            coordinator?.copyCurrent(); return true
        }
        table.setAccessibilityLabel("Recorded cleanup locations")
        let scroll = NativeFileScrollView()
        scroll.borderType = .noBorder; scroll.drawsBackground = false
        scroll.automaticallyAdjustsContentInsets = false
        scroll.contentInsets = NSEdgeInsets(top: 0, left: 0, bottom: 8, right: 16)
        scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay; scroll.verticalScroller?.controlSize = .small
        scroll.documentView = table
        coordinator.table = table; coordinator.scroll = scroll
        scroll.didScroll = { [weak coordinator] _ in coordinator?.recordViewport() }
        return scroll
    }

    func updateNSView(_ scroll: NativeFileScrollView, context: Context) {
        guard !context.coordinator.isDetached else { return }
        context.coordinator.reveal = reveal
        context.coordinator.table?.setAccessibilityHelp(reveal == nil ? "Copy a recorded location with Command-C." :
            "Copy a selected location with Command-C, or show it in Finder.")
        context.coordinator.setInteractive(!isUpdating)
        // A newly mounted table may need the retained snapshot. Existing
        // documents stay in place until the next prepared result arrives.
        guard !isUpdating || !context.coordinator.hasSnapshot || targets.isEmpty else { return }
        context.coordinator.update(targets, key: contextKey, viewport: viewport)
    }
    static func dismantleNSView(_ scroll: NativeFileScrollView, coordinator: FindingTargetsCoordinator) {
        coordinator.detach(); scroll.documentView = nil
    }
}
