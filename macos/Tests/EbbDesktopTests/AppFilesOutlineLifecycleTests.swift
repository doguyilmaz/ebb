import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class AppFilesOutlineLifecycleTests: XCTestCase {
    private func app(_ sizes: [UInt64]) -> InstalledApp {
        let targets = sizes.enumerated().map { Target(path: "/Users/sample/Library/Caches/com.example/item-\($0.offset)", bytes: $0.element, alloc: $0.element) }
        return InstalledApp(name: "Example", bundleId: "com.example", path: "/Applications/Example.app", bytes: 100, alloc: 100, apple: false, rootOwned: false, executable: "Example", leftovers: targets)
    }

    func testRefreshKeepsTheSameHighlightedFileWhenSizesReorderRows() throws {
        let initial = AppFileInventory(app: app([10, 20, 30]))
        var selected: Set<String> = []
        let coordinator = AppFilesOutlineCoordinator(selection: Binding(get: { selected }, set: { selected = $0 }))
        let scroll = AppFilesOutline.makeScrollView(coordinator: coordinator)
        scroll.frame = NSRect(x: 0, y: 0, width: 610, height: 350)
        let table = try XCTUnwrap(coordinator.table)
        coordinator.update(initial)
        let target = try XCTUnwrap(initial.roots.flatMap(\.children).first { $0.path?.hasSuffix("item-0") == true })
        table.selectRowIndexes(IndexSet(integer: table.row(forItem: target)), byExtendingSelection: false)
        coordinator.update(AppFileInventory(app: app([40, 20, 30])))
        let highlighted = table.item(atRow: table.selectedRow) as? AppFileNode
        XCTAssertEqual(highlighted?.key, target.key)
        coordinator.toggleCurrent()
        XCTAssertEqual(selected, [target.key], "Space should still select the file the user highlighted")
    }

    func testDismantleDisconnectsActionsOnARetainedNativeOutline() throws {
        let inventory = AppFileInventory(app: app([10, 20]))
        var selected: Set<String> = []
        let coordinator = AppFilesOutlineCoordinator(selection: Binding(get: { selected }, set: { selected = $0 }))
        let scroll = AppFilesOutline.makeScrollView(coordinator: coordinator)
        let table = try XCTUnwrap(coordinator.table as? AppFilesOutlineView)
        coordinator.update(inventory)
        table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        AppFilesOutline.dismantleNSView(scroll, coordinator: coordinator)
        coordinator.update(inventory)
        coordinator.toggle(inventory.roots[0])
        coordinator.toggleCurrent()
        XCTAssertTrue(selected.isEmpty)
        XCTAssertNil(table.dataSource)
        XCTAssertNil(table.delegate)
        XCTAssertNil(table.toggleCurrent)
        XCTAssertNil(table.copyCurrent)
        XCTAssertNil(table.inspectCurrent)
        XCTAssertNil(table.contextMenuProvider)
    }

    func testRemovalMenuAppliesTheDisplayedOperationAfterAGroupSelectionChanges() throws {
        let inventory = AppFileInventory(app: app([10, 20]))
        let group = try XCTUnwrap(inventory.roots.first { $0.children.count == 2 })
        let onePath = try XCTUnwrap(group.children.first?.path)
        let unrelated = "/another-app/keep"
        var selected: Set<String> = group.removablePaths.union([unrelated])
        let coordinator = AppFilesOutlineCoordinator(selection: Binding(get: { selected }, set: { selected = $0 }))
        let scroll = AppFilesOutline.makeScrollView(coordinator: coordinator)
        defer { AppFilesOutline.dismantleNSView(scroll, coordinator: coordinator) }
        let table = try XCTUnwrap(coordinator.table)
        coordinator.update(inventory)
        let row = table.row(forItem: group)

        let keep = try XCTUnwrap(coordinator.menu(row: row))
        XCTAssertEqual(keep.items.last?.title, "Keep these files")
        selected.remove(onePath)
        keep.performActionForItem(at: keep.items.count - 1)
        XCTAssertEqual(selected, [unrelated])

        selected = [unrelated, onePath]
        let include = try XCTUnwrap(coordinator.menu(row: row))
        XCTAssertEqual(include.items.last?.title, "Select for removal")
        selected = group.removablePaths.union([unrelated])
        include.performActionForItem(at: include.items.count - 1)
        XCTAssertEqual(selected, group.removablePaths.union([unrelated]))
    }

    func testOnlyFreshRemovalMenusCanSelectFilesAfterResumingOrReturningToTheFilter() throws {
        let inventory = AppFileInventory(app: app([10, 20]))
        let node = try XCTUnwrap(inventory.roots.flatMap(\.children).first)
        let path = try XCTUnwrap(node.path)
        var selected: Set<String> = []
        let coordinator = AppFilesOutlineCoordinator(selection: Binding(get: { selected }, set: { selected = $0 }))
        let scroll = AppFilesOutline.makeScrollView(coordinator: coordinator)
        defer { AppFilesOutline.dismantleNSView(scroll, coordinator: coordinator) }
        let table = try XCTUnwrap(coordinator.table)
        coordinator.update(inventory)

        let beforeSuspension = try XCTUnwrap(coordinator.menu(row: table.row(forItem: node)))
        coordinator.selectionEnabled = false
        beforeSuspension.performActionForItem(at: beforeSuspension.items.count - 1)
        XCTAssertTrue(selected.isEmpty)
        coordinator.selectionEnabled = true
        beforeSuspension.performActionForItem(at: beforeSuspension.items.count - 1)
        XCTAssertTrue(selected.isEmpty)

        selected = []
        let beforeFilter = try XCTUnwrap(coordinator.menu(row: table.row(forItem: node)))
        coordinator.update(inventory, filter: AppFileFilter(query: "absent"))
        coordinator.update(inventory)
        beforeFilter.performActionForItem(at: beforeFilter.items.count - 1)
        XCTAssertTrue(selected.isEmpty)

        let current = try XCTUnwrap(coordinator.menu(row: table.row(forItem: node)))
        XCTAssertEqual(current.items.last?.title, "Select for removal")
        current.performActionForItem(at: current.items.count - 1)
        XCTAssertEqual(selected, [path])
    }

    func testDismantleReleasesSelectionAndRevealOwnersWithTheCoordinatorRetained() {
        weak var releasedState: AppRemovalState?
        weak var releasedStore: EbbStore?
        var retained: AppFilesOutlineCoordinator?
        var retainedScroll: NSScrollView?
        autoreleasepool {
            let owner = AppRemovalState(app: app([10, 20]))
            let store = EbbStore()
            releasedState = owner; releasedStore = store
            let coordinator = AppFilesOutlineCoordinator(selection: Binding(get: { owner.selected }, set: { owner.selected = $0 }))
            coordinator.reveal = { store.reveal($0) }
            let scroll = AppFilesOutline.makeScrollView(coordinator: coordinator)
            coordinator.update(owner.inventory)
            retained = coordinator; retainedScroll = scroll
            AppFilesOutline.dismantleNSView(scroll, coordinator: coordinator)
        }
        XCTAssertNotNil(retained)
        XCTAssertNotNil(retainedScroll)
        XCTAssertNil(releasedState)
        XCTAssertNil(releasedStore)
    }

    func testProtectedGroupsStartCollapsedWithoutLosingManualExpansionOrPaths() throws {
        func inventory(_ size: UInt64) -> AppFileInventory {
            let shared = "/Users/sample/Library/Group Containers/group.example"
            let target = "/Users/sample/Library/Caches/com.example/cache"
            return AppFileInventory(app: InstalledApp(name: "Example", bundleId: "com.example", path: "/Applications/Example.app", bytes: 100, alloc: 100, apple: false, rootOwned: false, executable: "Example", leftovers: [Target(path: shared, bytes: size, alloc: size), Target(path: target, bytes: size, alloc: size)], sharedPaths: [shared]))
        }
        let first = inventory(10)
        let coordinator = AppFilesOutlineCoordinator(selection: .constant([]))
        let scroll = AppFilesOutline.makeScrollView(coordinator: coordinator)
        let table = try XCTUnwrap(coordinator.table)
        coordinator.update(first)
        let kept = try XCTUnwrap(first.roots.first { !$0.children.isEmpty && $0.removablePaths.isEmpty })
        let removable = try XCTUnwrap(first.roots.first { !$0.children.isEmpty && !$0.removablePaths.isEmpty })
        XCTAssertFalse(table.isItemExpanded(kept))
        XCTAssertEqual(kept.children.count, 1)
        XCTAssertNotNil(kept.keptReason)
        XCTAssertTrue(table.isItemExpanded(removable))
        table.expandItem(kept); table.collapseItem(removable)
        let keptFile = try XCTUnwrap(kept.children.first)
        let menu = try XCTUnwrap(coordinator.menu(row: table.row(forItem: keptFile)))
        XCTAssertEqual(menu.items.map(\.title), ["Copy location", "Show in Finder"])
        let refreshed = inventory(20)
        coordinator.update(refreshed)
        XCTAssertTrue(table.isItemExpanded(try XCTUnwrap(refreshed.roots.first { $0.key == kept.key })))
        XCTAssertFalse(table.isItemExpanded(try XCTUnwrap(refreshed.roots.first { $0.key == removable.key })))
        XCTAssertEqual(refreshed.roots.flatMap(\.children).count, 2)
        AppFilesOutline.dismantleNSView(scroll, coordinator: coordinator)
    }

    func testADeletedHighlightDoesNotMoveToAnotherFile() throws {
        let inventory = AppFileInventory(app: app([10, 20, 30]))
        var selected: Set<String> = []
        let coordinator = AppFilesOutlineCoordinator(selection: Binding(get: { selected }, set: { selected = $0 }))
        let scroll = AppFilesOutline.makeScrollView(coordinator: coordinator)
        defer { AppFilesOutline.dismantleNSView(scroll, coordinator: coordinator) }
        let table = try XCTUnwrap(coordinator.table)
        coordinator.update(inventory)
        let deleted = try XCTUnwrap(inventory.roots.flatMap(\.children).first { $0.path?.hasSuffix("item-2") == true })
        table.selectRowIndexes(IndexSet(integer: table.row(forItem: deleted)), byExtendingSelection: false)
        coordinator.update(AppFileInventory(app: app([10, 20])))
        XCTAssertEqual(table.selectedRow, -1)
        coordinator.toggleCurrent()
        XCTAssertTrue(selected.isEmpty)
    }

    func testMetadataRefreshKeepsScrollOriginWithAnOffscreenHighlight() throws {
        let sizes = (1...100).map { UInt64($0) }
        let inventory = AppFileInventory(app: app(sizes))
        let coordinator = AppFilesOutlineCoordinator(selection: .constant([]))
        let scroll = AppFilesOutline.makeScrollView(coordinator: coordinator)
        defer { AppFilesOutline.dismantleNSView(scroll, coordinator: coordinator) }
        scroll.frame = NSRect(x: 0, y: 0, width: 610, height: 350)
        let table = try XCTUnwrap(coordinator.table)
        coordinator.update(inventory)
        scroll.layoutSubtreeIfNeeded(); table.layoutSubtreeIfNeeded()
        table.selectRowIndexes(IndexSet(integer: table.numberOfRows - 1), byExtendingSelection: false)
        scroll.contentView.scroll(to: NSPoint(x: 0, y: 1000))
        scroll.reflectScrolledClipView(scroll.contentView)
        let origin = scroll.contentView.bounds.origin
        XCTAssertGreaterThan(origin.y, 500)
        coordinator.update(AppFileInventory(app: app(sizes.map { $0 + 1 })))
        scroll.layoutSubtreeIfNeeded(); table.layoutSubtreeIfNeeded()
        XCTAssertEqual(scroll.contentView.bounds.origin.y, origin.y, accuracy: 0.5)
        XCTAssertEqual(table.selectedRow, table.numberOfRows - 1)
    }

    func testRefreshRetainsTheReadPositionWithoutAHighlightedRowWhenFilesAreInsertedAboveIt() throws {
        let targets = (0..<100).map { Target(path: "/Users/sample/Library/Caches/com.example/item-\($0)", bytes: UInt64($0 + 1), alloc: UInt64($0 + 1)) }
        func inventory(extra: Bool) -> AppFileInventory {
            let new = Target(path: "/Users/sample/Library/Caches/com.example/new", bytes: 500, alloc: 500)
            return .init(app: .init(name: "Example", bundleId: "com.example", path: "/Applications/Example.app", bytes: 100, alloc: 100, apple: false, rootOwned: false, executable: "Example", leftovers: extra ? targets + [new] : targets))
        }
        let coordinator = AppFilesOutlineCoordinator(selection: .constant([]))
        let scroll = try XCTUnwrap(AppFilesOutline.makeScrollView(coordinator: coordinator) as? NativeFileScrollView)
        defer { AppFilesOutline.dismantleNSView(scroll, coordinator: coordinator) }
        scroll.frame = NSRect(x: 0, y: 0, width: 610, height: 350)
        let table = try XCTUnwrap(coordinator.table)
        coordinator.update(inventory(extra: false))
        scroll.layoutSubtreeIfNeeded()
        scroll.restore(to: 20 * 58 + 9); scroll.layoutSubtreeIfNeeded()
        XCTAssertEqual(table.selectedRow, -1)
        let anchor = try XCTUnwrap(table.item(atRow: 20) as? AppFileNode).key
        coordinator.update(inventory(extra: true))
        XCTAssertEqual(scroll.retainedPosition, 21 * 58 + 9)
        scroll.layoutSubtreeIfNeeded()
        XCTAssertEqual(scroll.contentView.bounds.minY, 21 * 58 + 9, accuracy: 0.5)
        XCTAssertEqual((table.item(atRow: 21) as? AppFileNode)?.key, anchor)
        XCTAssertEqual(table.selectedRow, -1)
    }
}
