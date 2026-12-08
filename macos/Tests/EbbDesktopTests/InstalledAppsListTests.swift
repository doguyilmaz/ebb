import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class InstalledAppsListTests: XCTestCase {
    func testSameNamedInstallationsRetainSearchableBundleAndLocationHints() {
        let local = "/Applications/Harbor Studio.app"
        let external = "/Volumes/Editing Disk/Applications/Harbor Studio.app"
        let preview = "/Applications/Harbor Studio Preview.app"
        let unique = "/Applications/Separate.app"
        let apps = [local, external, preview, unique].enumerated().map { index, path in
            ApplicationMetadata(name: index == 3 ? "Separate" : index == 2 ? "harbor studio" : "Harbor Studio",
                                bundleId: "org.example.\(index)", path: path)
        }
        let listing = InstalledAppsListing(catalogue: apps)
        XCTAssertEqual(listing.installationHint(for: local), "Harbor Studio.app · /Applications")
        XCTAssertEqual(listing.installationHint(for: external), "Harbor Studio.app · Editing Disk / Applications")
        XCTAssertEqual(listing.installationHint(for: preview), "Harbor Studio Preview.app")
        XCTAssertNil(listing.installationHint(for: unique))
        XCTAssertEqual(listing.matching("Harbor Studio Preview").paths, [preview])
        let filtered = listing.matching("Editing Disk")
        XCTAssertEqual(filtered.paths, [external])
        XCTAssertEqual(filtered.installationHint(for: external), listing.installationHint(for: external))
    }

    func testSameNamedRowsKeepTheirIdentityAndCheckStatusInSeparateLines() throws {
        let preview = ApplicationMetadata(name: "Harbor Studio", bundleId: "org.example.preview",
                                          path: "/Applications/Harbor Studio Preview.app")
        let stable = ApplicationMetadata(name: preview.name, bundleId: "org.example.stable", path: "/Applications/Harbor Studio.app")
        let coordinator = InstalledAppsListCoordinator(selection: .constant(preview.path))
        let scroll = InstalledAppsList.makeScroll(coordinator: coordinator)
        defer { coordinator.detach() }
        scroll.frame = CGRect(x: 0, y: 0, width: 330, height: 300)
        let table = try XCTUnwrap(coordinator.table)
        let listing = InstalledAppsListing(catalogue: [preview, stable])
        coordinator.update(listing: listing, running: [])
        scroll.layoutSubtreeIfNeeded()
        let cell = try XCTUnwrap(table.view(atColumn: 0, row: 0, makeIfNecessary: true) as? InstalledAppListCell)
        cell.layoutSubtreeIfNeeded()
        XCTAssertEqual(cell.detail.stringValue, "Harbor Studio Preview.app")
        XCTAssertEqual(cell.detailStatus.stringValue, "Not checked")
        let detailFrame = cell.detail.frame
        XCTAssertLessThanOrEqual(cell.detailStatus.frame.maxY, detailFrame.minY)
        XCTAssertLessThanOrEqual(detailFrame.maxY, cell.name.frame.minY)
        coordinator.update(listing: listing, running: [], captions: [FilePathKey(path: preview.path): "Ready to review"])
        cell.layoutSubtreeIfNeeded()
        XCTAssertEqual(cell.detailStatus.stringValue, "Ready to review")
        XCTAssertEqual(cell.detail.frame, detailFrame)
        XCTAssertTrue(cell.accessibilityLabel()?.contains(preview.path) == true)
    }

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

    func testInsertingAnUnrelatedAppRetainsTheRowBeingReadInsteadOfJumpingToSelection() throws {
        let apps = (0..<160).map { InstalledApp(name: "App \($0)", bundleId: "org.example.\($0)", path: "/owned/Apps/\($0).app", bytes: 1, alloc: 1, apple: false, rootOwned: false, executable: "App") }
        let coordinator = InstalledAppsListCoordinator(selection: .constant(apps[3].path))
        let scroll = try XCTUnwrap(InstalledAppsList.makeScroll(coordinator: coordinator) as? NativeFileScrollView)
        scroll.frame = CGRect(x: 0, y: 0, width: 330, height: 300)
        coordinator.update(listing: InstalledAppsListing(apps: apps), running: [])
        scroll.layoutSubtreeIfNeeded(); scroll.restore(to: 70 * 66 + 9); scroll.layoutSubtreeIfNeeded()
        let added = InstalledApp(name: "New app", bundleId: "org.example.new", path: "/owned/New.app", bytes: 1, alloc: 1, apple: false, rootOwned: false, executable: "App")
        coordinator.update(listing: InstalledAppsListing(apps: [added] + apps), running: [])
        XCTAssertEqual(scroll.retainedPosition, 71 * 66 + 9)
        XCTAssertEqual(coordinator.table?.selectedRow, 4)
        coordinator.update(listing: InstalledAppsListing(apps: [added] + apps), running: [], context: UUID())
        scroll.layoutSubtreeIfNeeded()
        XCTAssertTrue(try XCTUnwrap(coordinator.table).visibleRect.intersects(try XCTUnwrap(coordinator.table).rect(ofRow: 4)), "An explicit search or sort context still brings the selected app into view")
        coordinator.detach()
    }
}
