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

    func testReviewFilterFindsAnAmbiguousHelperByEitherAppLocationOrTheIdentifier() async {
        let identifier = "com.example.archive-studio"
        let paths = ["/Applications/Archive Studio.app", "/Volumes/Projects/Copies/Archive Studio.app"]
        let helper = BackgroundItem(path: "/fixture/render-job.plist", label: "com.example.render-job", executable: "/bin/sh",
            scope: .userAgents, status: .targetFound,
            applicationReferences: [.ambiguousAssociation(identifier: identifier, candidatePaths: paths, hasMore: false)])
        let snapshot = BackgroundInventorySnapshot(items: [helper], unreadableSources: [], limited: false, checkedAt: .now)
        let state = BackgroundWorkspaceFixture.state(snapshot)
        await state.load()
        state.filter = .review
        for term in [identifier, "/Applications/", "/Volumes/Projects/", "render-job.plist"] {
            state.query = term
            XCTAssertEqual(state.listing, [helper])
        }
        state.query = "unrelated"
        XCTAssertTrue(state.listing.isEmpty)
        let cell = BackgroundItemCell(frame: NSRect(x: 0, y: 0, width: 345, height: 76))
        cell.configure(item: helper)
        XCTAssertEqual(cell.name.stringValue, helper.label)
        XCTAssertEqual(cell.label.stringValue, "render-job.plist")
        XCTAssertTrue(cell.appIcon.isHidden)
        XCTAssertTrue(cell.scope.stringValue.contains("Multiple app matches"))
    }

    func testRefreshingRowsRetainsTheVisibleAnchorAndFilteringStartsAtTheTop() async throws {
        let inventory = BackgroundWorkspaceFixture.inventory(count: 160)
        let state = BackgroundWorkspaceFixture.state(inventory)
        await state.load()
        let scroll = NativeFileScrollView(frame: CGRect(x: 0, y: 0, width: 345, height: 300))
        let table = NSTableView(); table.rowHeight = 76; table.intercellSpacing = .zero
        table.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier("item")))
        scroll.documentView = table
        let coordinator = BackgroundItemsListCoordinator(state: state)
        coordinator.table = table; coordinator.scroll = scroll; table.dataSource = coordinator; table.delegate = coordinator
        scroll.didScroll = { [weak coordinator] in coordinator?.scrolled($0) }
        defer { coordinator.detach() }
        coordinator.update(items: inventory.items, reveal: { _ in })
        scroll.restore(to: 70 * 76 + 9)
        state.selectedID = inventory.items[75].id
        let inserted = BackgroundItem(path: "/owned/new.plist", label: "org.example.new", executable: nil, scope: .userAgents, status: .unverified)
        coordinator.update(items: [inserted] + inventory.items, reveal: { _ in })
        XCTAssertEqual(scroll.retainedPosition, 71 * 76 + 9, "The row above the viewport can be inserted without shifting the item being read")
        XCTAssertEqual(table.selectedRow, 76)
        state.query = "Studio 15"
        coordinator.update(items: state.listing, reveal: { _ in })
        XCTAssertEqual(scroll.retainedPosition, 0)
        XCTAssertEqual(state.selectedID, state.listing.first?.id)
        coordinator.detach()
        XCTAssertNil(scroll.didScroll); XCTAssertNil(table.delegate); XCTAssertNil(table.dataSource)
    }
}
