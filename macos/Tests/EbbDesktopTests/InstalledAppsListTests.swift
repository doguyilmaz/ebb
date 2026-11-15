import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class InstalledAppsListTests: XCTestCase {
    func testReorderingPreservesTheSelectedApplicationByPath() {
        let apps = (0..<3).map { index in
            InstalledApp(name: "App \(index)", bundleId: "com.example.\(index)", path: "/Applications/\(index).app", bytes: 1, alloc: 1, apple: false, rootOwned: false, executable: "App")
        }
        var selected: String? = apps[1].path
        let coordinator = InstalledAppsListCoordinator(selection: Binding(get: { selected }, set: { selected = $0 }))
        let table = NSTableView()
        table.dataSource = coordinator
        table.delegate = coordinator
        coordinator.table = table
        coordinator.update(listing: InstalledAppsListing(apps: apps), running: [])
        XCTAssertEqual(table.selectedRow, 1)
        table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        coordinator.tableViewSelectionDidChange(Notification(name: NSTableView.selectionDidChangeNotification))
        XCTAssertEqual(selected, apps[0].path)
        coordinator.update(listing: InstalledAppsListing(apps: apps.reversed()), running: [])
        XCTAssertEqual(table.selectedRow, 2)
        XCTAssertEqual(selected, apps[0].path)
    }

    func testProgrammaticAppSelectionBringsAnOffscreenRowIntoView() {
        let apps = (0..<1000).map { index in
            InstalledApp(name: "App \(index)", bundleId: "com.example.\(index)", path: "/scan/Apps/\(index).app", bytes: 1, alloc: 1, apple: false, rootOwned: false, executable: "App")
        }
        let table = NSTableView(frame: NSRect(x: 0, y: 0, width: 330, height: 330))
        table.rowHeight = 66
        table.headerView = nil
        table.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier("app")))
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 330, height: 330))
        scroll.documentView = table
        let coordinator = InstalledAppsListCoordinator(selection: .constant(apps[700].path))
        table.dataSource = coordinator
        table.delegate = coordinator
        coordinator.table = table
        coordinator.update(listing: InstalledAppsListing(apps: apps), running: [])
        scroll.layoutSubtreeIfNeeded()
        XCTAssertEqual(table.selectedRow, 700)
        XCTAssertTrue(table.visibleRect.intersects(table.rect(ofRow: 700)))
    }
}
