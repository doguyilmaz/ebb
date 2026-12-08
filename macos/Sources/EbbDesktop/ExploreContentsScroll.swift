import AppKit
import SwiftUI

struct ExploreContentsScroll: NSViewRepresentable {
    struct Reading: Equatable {
        let path: String
        let filter: String
        let sort: ContentsSort
        let revision: Int
        let emptyMessage: String?

        static func == (lhs: Self, rhs: Self) -> Bool {
            FilePathKey.matches(lhs.path, rhs.path) && lhs.filter == rhs.filter && lhs.sort == rhs.sort &&
                lhs.revision == rhs.revision && lhs.emptyMessage == rhs.emptyMessage
        }
    }

    struct Appearance: Equatable {
        let mode: ExplorerMode
        let unique: Bool
        let age: Bool
        let now: Double
        let total: UInt64
        let hoverContext: UUID?
        let selectedPaths: FilePathSet
        let allowsLiveFileActions: Bool
    }

    let store: EbbStore
    let rows: [ExploreFolderEntry]
    let reading: Reading
    let appearance: Appearance
    var reveal: ExploreState.ContentsReveal? = nil
    var outsideFilter: DiskMapHoverItem? = nil
    let openFolder: (String) -> Void

    func makeCoordinator() -> ExploreContentsTableCoordinator { ExploreContentsTableCoordinator() }

    func makeNSView(context: Context) -> NativeFileScrollView {
        let table = NSTableView()
        table.headerView = nil
        table.style = .plain
        table.backgroundColor = .clear
        table.selectionHighlightStyle = .none
        table.intercellSpacing = CGSize(width: 0, height: 4)
        table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        table.setAccessibilityLabel("Map contents")
        let column = NSTableColumn(identifier: .init("contents"))
        column.width = 300
        column.minWidth = 100
        column.resizingMask = [.autoresizingMask]
        table.addTableColumn(column)
        table.delegate = context.coordinator
        table.dataSource = context.coordinator

        let scroll = NativeFileScrollView()
        scroll.documentView = table
        scroll.fitsSingleTableColumn = true
        scroll.drawsBackground = false
        scroll.automaticallyAdjustsContentInsets = false
        scroll.contentInsets = NSEdgeInsets(top: 0, left: 0, bottom: 24, right: 0)
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.verticalScroller?.controlSize = .small
        scroll.horizontalScrollElasticity = .none
        ScrollBottomFadeView.install(in: scroll, color: EbbTheme.nativePanel)
        context.coordinator.mount(table, in: scroll)
        return scroll
    }

    func updateNSView(_ scroll: NativeFileScrollView, context: Context) {
        context.coordinator.update(self, enabled: context.environment.isEnabled)
    }

    static func dismantleNSView(_ scroll: NativeFileScrollView, coordinator: ExploreContentsTableCoordinator) {
        coordinator.detach()
    }
}
