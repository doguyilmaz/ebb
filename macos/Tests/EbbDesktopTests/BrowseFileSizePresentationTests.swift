import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class BrowseFileSizePresentationTests: XCTestCase {
    func testNameCellKeepsTheParentOfAFileStartingWithACombiningMark() throws {
        let coordinator = NativeFileTableCoordinator(state: ExploreState(), selection: .constant([]))
        let container = NativeFileTable.makeContainer(coordinator: coordinator)
        let table = try XCTUnwrap(container.scroll.documentView as? NativeFileTableView)
        let name = try XCTUnwrap(table.tableColumn(withIdentifier: .init("name")))
        let leaf = "\u{0301}image.png"
        let directory = "/Owned/Photos"
        coordinator.basePath = directory
        coordinator.update(items: [.init(path: directory + "/" + leaf, name: leaf, kind: "file", alloc: 1, bytes: 1, files: 1, modified: 0)], key: directory)
        let cell = try XCTUnwrap(coordinator.tableView(table, viewFor: name, row: 0) as? NativeFileCell)
        XCTAssertEqual(cell.name.stringValue, leaf)
        XCTAssertEqual(cell.detail.stringValue, "Photos")
    }

    func testListedSizeSharesUseAlignedTextAndAnAccessibleMeaning() throws {
        let coordinator = NativeFileTableCoordinator(state: ExploreState(), selection: .constant([]))
        let container = NativeFileTable.makeContainer(coordinator: coordinator)
        let table = try XCTUnwrap(container.scroll.documentView as? NativeFileTableView)
        let size = try XCTUnwrap(table.tableColumn(withIdentifier: NSUserInterfaceItemIdentifier("size")))
        let files = [30, 10, 0].enumerated().map { index, bytes in
            FileItem(path: "/Owned/\(index).bin", name: "\(index).bin", kind: "file", alloc: UInt64(bytes),
                     bytes: UInt64(bytes), files: 1, modified: 0)
        }
        coordinator.update(items: files, key: "all")
        for (row, fraction) in [0.75, 0.25, 0.0].enumerated() {
            let cell = try XCTUnwrap(coordinator.tableView(table, viewFor: size, row: row) as? NativeFileValueCell)
            cell.frame = CGRect(x: 0, y: 0, width: size.width, height: table.rowHeight)
            cell.layoutSubtreeIfNeeded()
            let expected = fraction.formatted(.percent)
            let share = try XCTUnwrap(cell.share)
            XCTAssertEqual(share.stringValue, expected)
            XCTAssertEqual(share.accessibilityLabel(), expected + " of listed allocated space")
            XCTAssertGreaterThan(share.frame.width, 0)
            XCTAssertEqual(share.frame.maxX, cell.value.frame.maxX)
            XCTAssertFalse(share.frame.intersects(cell.value.frame))
            cell.setSizeShare(nil)
            XCTAssertTrue(share.isHidden)
            XCTAssertTrue(share.stringValue.isEmpty)
            XCTAssertNil(cell.toolTip)
        }

        coordinator.update(items: [files[2]], key: "zero")
        let zero = try XCTUnwrap(coordinator.tableView(table, viewFor: size, row: 0) as? NativeFileValueCell)
        zero.layoutSubtreeIfNeeded()
        XCTAssertNotEqual(zero.share?.isHidden, false)
        XCTAssertNil(zero.toolTip)
    }
}
