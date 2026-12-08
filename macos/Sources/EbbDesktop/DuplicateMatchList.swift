import AppKit
import EbbCore
import SwiftUI

struct DuplicateMatchList: NSViewRepresentable {
    let groups: [DuplicateGroup]
    @ObservedObject var choices: DuplicateChoices
    var filterHits: [String: DuplicateFilterHit] = [:]
    var root: String?

    func makeCoordinator() -> DuplicateMatchListCoordinator { DuplicateMatchListCoordinator(choices: choices) }
    func makeNSView(context: Context) -> NSScrollView {
        let table = NativeFileTableView()
        table.headerView = nil; table.rowHeight = 84; table.intercellSpacing = .zero
        table.backgroundColor = .clear; table.allowsMultipleSelection = false
        table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        let column = NSTableColumn(identifier: .init("match")); column.minWidth = 150; column.width = 300
        column.maxWidth = 3000; column.resizingMask = [.autoresizingMask]
        table.focusRingType = .none
        table.addTableColumn(column); table.delegate = context.coordinator; table.dataSource = context.coordinator
        table.setAccessibilityLabel("Matching files")
        table.setAccessibilityHelp("Choose a file to compare its identical copies.")
        let scroll = DuplicateMatchScrollView(); scroll.documentView = table; scroll.drawsBackground = false
        scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true; scroll.scrollerStyle = .overlay
        scroll.verticalScroller?.controlSize = .small; scroll.horizontalScrollElasticity = .none
        context.coordinator.table = table
        return scroll
    }
    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.update(groups, filterHits: filterHits, root: root)
    }
}
