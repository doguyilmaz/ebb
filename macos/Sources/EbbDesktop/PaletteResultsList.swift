import AppKit
import SwiftUI

struct PaletteResultsList: NSViewRepresentable {
    let commands: [PaletteCommand]
    let selectedID: String?
    let select: (String) -> Void
    let choose: (String) -> Void
    let cancel: () -> Void
    func makeCoordinator() -> PaletteResultsCoordinator { PaletteResultsCoordinator() }
    func makeNSView(context: Context) -> NSScrollView {
        Self.makeScrollView(coordinator: context.coordinator)
    }
    static func makeScrollView(coordinator: PaletteResultsCoordinator) -> NSScrollView {
        let table = PaletteTableView()
        let column = NSTableColumn(identifier: .init("command"))
        column.width = 620
        table.addTableColumn(column)
        table.headerView = nil
        table.rowHeight = 56
        table.intercellSpacing = .zero
        table.backgroundColor = .clear
        table.focusRingType = .none
        table.allowsMultipleSelection = false
        table.floatsGroupRows = false
        table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        table.dataSource = coordinator
        table.delegate = coordinator
        table.target = coordinator
        table.action = #selector(PaletteResultsCoordinator.clicked(_:))
        table.chooseCurrent = { [weak coordinator] in coordinator?.chooseSelected() }
        table.cancel = { [weak coordinator] in coordinator?.cancel() }
        table.setAccessibilityLabel("Tasks, pages and scanned files")
        table.setAccessibilityHelp("Use arrow keys to choose a result, then press Return to open it.")
        let scroll = NativeFileScrollView()
        scroll.borderType = .noBorder
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.verticalScroller?.controlSize = .small
        scroll.automaticallyAdjustsContentInsets = false
        scroll.contentInsets = NSEdgeInsets(top: 4, left: 4, bottom: 6, right: 8)
        scroll.documentView = table
        coordinator.table = table
        return scroll
    }
    func updateNSView(_ scroll: NSScrollView, context: Context) {
        let coordinator = context.coordinator
        coordinator.select = select
        coordinator.choose = choose
        coordinator.cancel = cancel
        coordinator.update(commands, selectedID: selectedID)
    }
}
