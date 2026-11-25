import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class AppFileInventoryTests: XCTestCase {
    private let bundle = "/Applications/Example.app"
    private let cache = "/Users/sample/Library/Caches/com.example.app"
    private let data = "/Users/sample/Library/Application Support/Example"
    private let shared = "/Users/sample/Library/Group Containers/group.example"

    private func app(apple: Bool = false, authorized: Bool = false, targets: [Target]? = nil) -> InstalledApp {
        InstalledApp(name: "Example", bundleId: "com.example.app", path: bundle, bytes: 100, alloc: 100, apple: apple, rootOwned: false, executable: "Example", leftovers: targets ?? [Target(path: cache, bytes: 20, alloc: 20), Target(path: data, bytes: 30, alloc: 30), Target(path: shared, bytes: 40, alloc: 40)], sharedPaths: [shared], requiresAuthorization: authorized)
    }

    func testResetAndCacheSelectionsNeverContainBundleOrSharedData() {
        let inventory = AppFileInventory(app: app())
        XCTAssertEqual(inventory.removablePaths, [bundle, cache, data])
        XCTAssertEqual(inventory.resetPaths, [cache, data])
        XCTAssertEqual(inventory.cachePaths, [cache])
        XCTAssertEqual(inventory.bytes(in: [cache, data, shared, "/unknown"]), 50)
        XCTAssertEqual(AppFileInventory(app: app(apple: true)).removablePaths, [])
        XCTAssertEqual(AppFileInventory(app: app(authorized: true)).removablePaths, [cache, data])
    }

    func testCacheShortcutDoesNotSelectCookiesOrOtherWebData() {
        let cookie = "/Users/sample/Library/Cookies/com.example.app.binarycookies"
        let web = "/Users/sample/Library/WebKit/com.example.app"
        let inventory = AppFileInventory(app: app(targets: [Target(path: cache, bytes: 20, alloc: 20), Target(path: cookie, bytes: 10, alloc: 10), Target(path: web, bytes: 30, alloc: 30)]))
        XCTAssertEqual(inventory.cachePaths, [cache])
        XCTAssertTrue(inventory.resetPaths.contains(cookie))
        XCTAssertEqual(AppFileGroup.containing(cookie), .webData)
    }

    func testSavedPresetsLeaveServiceBrowserAndHistoryFilesForExplicitChoices() {
        let helper = "/Users/sample/Library/LaunchAgents/org.example.worker.plist"
        let browser = "/Users/sample/Library/Application Support/Google/Chrome/NativeMessagingHosts/org.example.bridge.json"
        let history = "/Users/sample/Library/Application Support/com.apple.sharedfilelist/com.apple.LSSharedFileList.ApplicationRecentDocuments/org.example.app.sfl4"
        let inventory = AppFileInventory(app: app(targets: [cache, data, helper, browser, history].map { Target(path: $0, bytes: 10, alloc: 10) }))
        XCTAssertEqual(inventory.applicationPaths, [bundle])
        XCTAssertEqual(inventory.ordinarySelection, [bundle, cache, data])
        XCTAssertEqual(inventory.resetPaths, [cache, data])
        XCTAssertEqual(inventory.cachePaths, [cache])
        XCTAssertEqual(inventory.personalHistoryPaths, [history])
        XCTAssertEqual(inventory.removablePaths, [bundle, cache, data, helper, browser, history])
        XCTAssertEqual(AppFileGroup.containing(browser), .connections)
    }

    func testRefreshRemovesNewlyProtectedSelectionWithoutSelectingNewFiles() {
        let state = AppRemovalState(app: app())
        state.selected = [cache, bundle]
        state.update(app(authorized: true))
        XCTAssertEqual(state.selected, [cache])
    }

    func testLargeInventoryRetainsEveryPathAndDeduplicatesRepeatedTargets() {
        let targets = (0..<2000).map { Target(path: "/Users/sample/Library/Preferences/com.example.\($0).plist", bytes: 1, alloc: 1) }
        let inventory = AppFileInventory(app: app(targets: targets + [targets[0]]))
        XCTAssertEqual(inventory.removablePaths.count, 2001)
        XCTAssertEqual(inventory.bytes(in: inventory.removablePaths), 2100)
        XCTAssertEqual(inventory.roots.flatMap(\.children).count, 2000)
    }

    func testGroupCheckboxPreservesOtherSelectionsAndNeverAddsKeptChildren() throws {
        var selected: Set<String> = [bundle]
        let coordinator = AppFilesOutlineCoordinator(selection: Binding(get: { selected }, set: { selected = $0 }))
        let inventory = AppFileInventory(app: app())
        coordinator.update(inventory)
        let group = try XCTUnwrap(inventory.roots.first { $0.children.contains { $0.path == cache } })
        coordinator.toggle(group)
        XCTAssertEqual(selected, [bundle, cache])
        coordinator.toggle(group)
        XCTAssertEqual(selected, [bundle])
        let kept = try XCTUnwrap(inventory.roots.first { $0.children.contains { $0.path == shared } })
        coordinator.toggle(kept)
        XCTAssertEqual(selected, [bundle])
    }

    func testNativeOutlineExposesEveryRowWithoutCollapsingOnSelectionUpdate() {
        let targets = (0..<2000).map { Target(path: "/Users/sample/Library/Preferences/com.example.\($0).plist", bytes: 1, alloc: 1) }
        let inventory = AppFileInventory(app: app(targets: targets))
        let coordinator = AppFilesOutlineCoordinator(selection: .constant(inventory.removablePaths))
        let table = NSOutlineView(frame: NSRect(x: 0, y: 0, width: 600, height: 400))
        table.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier("name")))
        table.outlineTableColumn = table.tableColumns[0]
        table.dataSource = coordinator
        table.delegate = coordinator
        coordinator.table = table
        coordinator.update(inventory)
        XCTAssertEqual(table.numberOfRows, 2002)
        let group = inventory.roots[1]
        table.collapseItem(group)
        coordinator.update(inventory)
        XCTAssertEqual(table.numberOfRows, 2)
        XCTAssertFalse(table.isItemExpanded(group))
    }
}
