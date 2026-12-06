import AppKit
import EbbRuntime
import SwiftUI

struct ImageCandidateList: NSViewRepresentable {
    let projection: ImageCandidateProjection
    let comparedPath: String?
    @ObservedObject var choices: ImageSearchChoices
    var isPDF = false
    func makeCoordinator() -> ImageCandidateListCoordinator { .init(choices: choices) }
    func makeNSView(context: Context) -> NSScrollView {
        let table = NativeFileTableView()
        table.style = .fullWidth
        table.headerView = nil; table.rowHeight = 72; table.intercellSpacing = .zero
        table.backgroundColor = .clear; table.allowsMultipleSelection = false; table.focusRingType = .none
        table.allowsEmptySelection = true
        table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        let column = NSTableColumn(identifier: .init("image")); column.minWidth = 120; column.width = 280; column.maxWidth = 3000; column.resizingMask = [.autoresizingMask]
        table.addTableColumn(column); table.delegate = context.coordinator; table.dataSource = context.coordinator
        table.setAccessibilityLabel(isPDF ? "PDFs ordered by resemblance" : "Images ordered by resemblance")
        table.setAccessibilityHelp("Use the arrow keys to choose a file for visual comparison.")
        let scroll = DuplicateMatchScrollView(); scroll.documentView = table; scroll.drawsBackground = false
        scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true; scroll.scrollerStyle = .overlay
        scroll.verticalScroller?.controlSize = .small; scroll.horizontalScrollElasticity = .none
        context.coordinator.table = table
        return scroll
    }
    func updateNSView(_ scroll: NSScrollView, context: Context) { context.coordinator.update(projection, comparedPath: comparedPath) }
}
