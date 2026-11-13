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
        coordinator.update(apps: apps, running: [])
        XCTAssertEqual(table.selectedRow, 1)
        table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        coordinator.tableViewSelectionDidChange(Notification(name: NSTableView.selectionDidChangeNotification))
        XCTAssertEqual(selected, apps[0].path)
        coordinator.update(apps: apps.reversed(), running: [])
        XCTAssertEqual(table.selectedRow, 2)
        XCTAssertEqual(selected, apps[0].path)
    }
}
