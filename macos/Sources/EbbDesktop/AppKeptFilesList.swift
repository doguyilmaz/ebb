import AppKit
import EbbCore
import SwiftUI

struct AppKeptFilesList: NSViewRepresentable {
    let locations: [ApplicationInspectionLocation]
    @Binding var selectedPath: String?

    func makeCoordinator() -> AppKeptFilesListCoordinator { .init() }
    func makeNSView(context: Context) -> NativeFileScrollView { Self.makeScroll(coordinator: context.coordinator) }
    func updateNSView(_ view: NativeFileScrollView, context: Context) {
        guard !context.coordinator.isDetached else { return }
        context.coordinator.select = { selectedPath = $0 }
        context.coordinator.update(locations, selectedPath: selectedPath, enabled: context.environment.isEnabled)
    }
    static func dismantleNSView(_ view: NativeFileScrollView, coordinator: AppKeptFilesListCoordinator) { coordinator.detach() }

    static func makeScroll(coordinator: AppKeptFilesListCoordinator) -> NativeFileScrollView {
        let table = NativeFileTableView(), scroll = NativeFileScrollView()
        table.style = .fullWidth
        table.headerView = nil; table.rowHeight = 58; table.intercellSpacing = .zero
        table.focusRingType = .none; table.backgroundColor = .clear; table.allowsMultipleSelection = false
        table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        let column = NSTableColumn(identifier: .init("kept")); column.minWidth = 120; column.resizingMask = .autoresizingMask
        table.addTableColumn(column); table.delegate = coordinator; table.dataSource = coordinator
        table.setAccessibilityLabel("Kept app locations")
        table.setAccessibilityHelp("Choose a location to read why it is kept. No files are selected for removal here.")
        scroll.documentView = table; scroll.drawsBackground = false; scroll.borderType = .noBorder
        scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true; scroll.scrollerStyle = .overlay
        scroll.verticalScroller?.controlSize = .small; scroll.horizontalScrollElasticity = .none
        coordinator.table = table; coordinator.scroll = scroll
        return scroll
    }
}
