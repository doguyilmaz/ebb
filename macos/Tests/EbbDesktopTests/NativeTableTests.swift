import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class NativeTableTests: XCTestCase {
    private func item(_ name: String, size: UInt64) -> FileItem { FileItem(path: "/scan/" + name, name: name, kind: "file", alloc: size, bytes: size, files: 1, modified: 1) }

    func testFirstRowRemainsBelowTheCustomHeader() {
        let container = NativeFileTableContainer(frame: CGRect(x: 0, y: 0, width: 900, height: 600))
        let table = NativeFileTableView()
        table.headerView = nil
        table.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier("name")))
        container.scroll.automaticallyAdjustsContentInsets = false
        container.scroll.documentView = table
        let coordinator = NativeFileTableCoordinator(state: ExploreState(), selection: .constant([]))
        table.dataSource = coordinator
        table.delegate = coordinator
        coordinator.table = table
        coordinator.update(items: [item("first", size: 100)], key: "/scan")
        container.layoutSubtreeIfNeeded()
        let firstRow = table.convert(table.rect(ofRow: 0), to: container)
        XCTAssertGreaterThanOrEqual(firstRow.minY, container.header.frame.maxY)
    }

    func testRowSelectionPreservesOtherFolderSelections() {
        var selected: Set<String> = ["/another-folder/keep"]
        let coordinator = NativeFileTableCoordinator(state: ExploreState(), selection: Binding(get: { selected }, set: { selected = $0 }))
        let table = NativeFileTableView()
        table.allowsMultipleSelection = true
        table.dataSource = coordinator
        table.delegate = coordinator
        coordinator.table = table
        coordinator.update(items: [item("small", size: 1), item("large", size: 100)], key: "/scan")
        table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        coordinator.tableViewSelectionDidChange(Notification(name: NSTableView.selectionDidChangeNotification))
        XCTAssertEqual(selected, ["/another-folder/keep", "/scan/large"])
    }

    func testSortingKeepsSelectedPathsAndVirtualDataSourceHandlesLargeLists() {
        var selected: Set<String> = ["/scan/item-9"]
        let state = ExploreState()
        let coordinator = NativeFileTableCoordinator(state: state, selection: Binding(get: { selected }, set: { selected = $0 }))
        let table = NativeFileTableView()
        table.allowsMultipleSelection = true
        table.dataSource = coordinator
        table.delegate = coordinator
        coordinator.table = table
        let items = (0..<2000).map { item("item-\($0)", size: UInt64($0)) }
        coordinator.update(items: items, key: "/scan")
        XCTAssertEqual(coordinator.numberOfRows(in: table), 2000)
        let before = table.selectedRowIndexes
        XCTAssertEqual(before, IndexSet(integer: 1990))
        coordinator.tableView(table, didClick: NSTableColumn(identifier: NSUserInterfaceItemIdentifier("name")))
        XCTAssertEqual(selected, ["/scan/item-9"])
        XCTAssertNotEqual(table.selectedRowIndexes, before)
        XCTAssertTrue(state.tableSortAscending)
    }

    func testHidingTheFileCountColumnFallsBackToSizeWithoutChangingSelectedPaths() {
        let state = ExploreState()
        state.tableSortColumn = "files"
        let selected: Set<String> = ["/scan/A large"]
        let coordinator = NativeFileTableCoordinator(state: state, selection: .constant(selected))
        let table = NativeFileTableView()
        let files = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("files"))
        table.addTableColumn(files)
        table.dataSource = coordinator
        table.delegate = coordinator
        coordinator.table = table
        let items = [
            FileItem(path: "/scan/A large", name: "A large", kind: "dir", alloc: 100, bytes: 100, files: 1, modified: 1),
            FileItem(path: "/scan/Z many", name: "Z many", kind: "dir", alloc: 1, bytes: 1, files: 100, modified: 1),
        ]
        coordinator.update(items: items, key: "/scan")
        XCTAssertEqual(table.selectedRow, 1)
        files.isHidden = true
        coordinator.update(items: items, key: "/scan")
        XCTAssertEqual(state.tableSortColumn, "size")
        XCTAssertFalse(state.tableSortAscending)
        XCTAssertEqual(table.selectedRow, 0)
        XCTAssertEqual(selected, ["/scan/A large"])
    }
}
