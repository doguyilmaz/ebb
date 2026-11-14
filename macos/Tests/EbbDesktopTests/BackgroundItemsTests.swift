import AppKit
import Foundation
import XCTest
@testable import EbbDesktop
@testable import EbbRuntime

@MainActor
final class BackgroundItemsTests: XCTestCase {
    func testNativeListKeepsSelectionByPathAndClearsAFilteredSelection() {
        let apps = (0..<3).map { index in
            BackgroundItem(path: "/fixture/\(index).plist", label: "com.example.\(index)", executable: nil, scope: .userAgents, status: .unverified)
        }
        let table = NSTableView()
        table.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier("item")))
        let coordinator = BackgroundItemsListCoordinator()
        coordinator.table = table
        table.dataSource = coordinator
        table.delegate = coordinator
        coordinator.update(items: apps, reveal: { _ in })
        table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        coordinator.update(items: Array(apps.reversed()), reveal: { _ in })
        XCTAssertEqual(table.selectedRow, 2)
        coordinator.update(items: [apps[1]], reveal: { _ in })
        XCTAssertEqual(table.selectedRow, -1)
    }

    func testInventoryIsCachedAcrossNavigationAndExplicitRefreshKeepsFilters() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("ebb-background-state-" + UUID().uuidString, isDirectory: true)
        let agents = root.appendingPathComponent("Library/LaunchAgents")
        try FileManager.default.createDirectory(at: agents, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = agents.appendingPathComponent("example.plist")
        let state = BackgroundItemsState(inventory: BackgroundInventory(environment: ["EBB_SANDBOX": "1", "EBB_HOME": root.path, "EBB_PORT": "47439"]))
        let missing = ["Label": "com.example.helper", "Program": root.appendingPathComponent("missing").path]
        try PropertyListSerialization.data(fromPropertyList: missing, format: .xml, options: 0).write(to: file)
        await state.load()
        XCTAssertEqual(state.snapshot?.items.first?.status, .targetUnavailable)
        try FileManager.default.removeItem(at: file)
        await state.load()
        XCTAssertEqual(state.snapshot?.items.count, 1)
        state.query = "helper"
        state.filter = .review
        state.requestRefresh()
        await state.load()
        XCTAssertTrue(state.snapshot?.items.isEmpty == true)
        XCTAssertEqual(state.query, "helper")
        XCTAssertEqual(state.filter, .review)
        XCTAssertFalse(state.loading)
        XCTAssertNil(state.error)
    }
}
