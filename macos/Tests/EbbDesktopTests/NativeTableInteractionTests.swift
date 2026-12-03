import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class NativeTableInteractionTests: XCTestCase {
    private func item(_ name: String, kind: String = "file", cloudProtected: Bool = false, ruleProtection: String? = nil, readOnlyVolume: Bool = false) -> FileItem {
        FileItem(path: "/scan/" + name, name: name, kind: kind, alloc: 1, bytes: 1, files: 1, modified: 1,
            cloudProtected: cloudProtected, ruleProtection: ruleProtection, readOnlyVolume: readOnlyVolume)
    }

    private func key(_ code: UInt16, repeat repeating: Bool = false, modifiers: NSEvent.ModifierFlags = []) throws -> NSEvent {
        try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: repeating, keyCode: code))
    }

    func testSpaceExplicitlyIncludesHighlightedRangeAndPreservesOtherFolders() throws {
        var selected: FilePathSet = ["/elsewhere/keep", "/scan/A"]
        let coordinator = NativeFileTableCoordinator(state: ExploreState(), selection: Binding(get: { selected }, set: { selected = $0 }))
        let container = NativeFileTable.makeContainer(coordinator: coordinator)
        let table = try XCTUnwrap(coordinator.table)
        coordinator.update(items: [item("A"), item("B"), item("C")], key: "/scan")
        table.selectRowIndexes(IndexSet(integersIn: 0..<2), byExtendingSelection: false)
        XCTAssertEqual(selected, ["/elsewhere/keep", "/scan/A"])
        XCTAssertTrue(coordinator.handleKey(try key(49)))
        XCTAssertEqual(selected, ["/elsewhere/keep", "/scan/A", "/scan/B"])
        XCTAssertTrue(coordinator.handleKey(try key(49, repeat: true)))
        XCTAssertEqual(selected.count, 3)
        XCTAssertTrue(coordinator.handleKey(try key(49)))
        XCTAssertEqual(selected, ["/elsewhere/keep"])
        XCTAssertFalse(coordinator.handleKey(try key(49, modifiers: .command)))
        withExtendedLifetime(container) {}
    }

    func testMixedCloudSelectionOnlyAddsEligibleRowsAndCanRemoveAnOldSelection() throws {
        var selected: FilePathSet = ["/elsewhere/keep"]
        let coordinator = NativeFileTableCoordinator(state: ExploreState(), selection: Binding(get: { selected }, set: { selected = $0 }))
        let container = NativeFileTable.makeContainer(coordinator: coordinator)
        let table = try XCTUnwrap(coordinator.table)
        let protected = item("caf\u{e9}.pdf", cloudProtected: true)
        let eligible = item("cafe\u{301}.pdf")
        coordinator.update(items: [protected, eligible], key: "/scan")
        let column = try XCTUnwrap(table.tableColumns.first)
        let cell = try XCTUnwrap(coordinator.tableView(table, viewFor: column, row: 0) as? NativeFileCell)
        XCTAssertTrue(cell.check.isHidden)
        XCTAssertFalse(cell.protectedMark.isHidden)
        XCTAssertTrue(cell.detail.stringValue.contains("Cloud location"))
        let protectedMenu = try XCTUnwrap(coordinator.menu(row: 0))
        XCTAssertEqual(protectedMenu.items.last?.title, CleanupProtection.cloud.title)
        XCTAssertNil(protectedMenu.items.last?.action)

        table.selectRowIndexes(IndexSet(integersIn: 0..<2), byExtendingSelection: false)
        XCTAssertTrue(coordinator.handleKey(try key(49)))
        XCTAssertEqual(selected, ["/elsewhere/keep", eligible.path])
        XCTAssertTrue(coordinator.handleKey(try key(49)))
        let mixed = try XCTUnwrap(coordinator.menu(row: 1))
        XCTAssertEqual(mixed.items.last?.title, "Add to cleanup")
        mixed.performActionForItem(at: mixed.items.count - 1)
        XCTAssertEqual(selected, ["/elsewhere/keep", eligible.path])
        selected.insert(protected.path)
        let remove = try XCTUnwrap(coordinator.menu(row: 0))
        XCTAssertEqual(remove.items.last?.title, "Remove 2 items from cleanup")
        remove.performActionForItem(at: remove.items.count - 1)
        XCTAssertEqual(selected, ["/elsewhere/keep"])
        withExtendedLifetime(container) {}
    }

    func testOnlineOnlyFolderKeepsItsDetailsAndStopsLiveActions() throws {
        var selected: FilePathSet = []
        let offline = FileItem(path: "/scan/Archive", name: "Archive", kind: "dir", alloc: 8192, bytes: 0,
                               files: 9, modified: 1, cloudProtected: true, onlineOnly: true)
        let coordinator = NativeFileTableCoordinator(state: ExploreState(), selection: Binding(get: { selected }, set: { selected = $0 }))
        let container = NativeFileTable.makeContainer(coordinator: coordinator)
        let table = try XCTUnwrap(coordinator.table)
        coordinator.state.tableSortColumn = "size"
        coordinator.open = { _ in XCTFail("Online-only folder should show details first") }
        coordinator.reveal = { _ in XCTFail("Online-only folder should stay in place") }
        var inspected: String?
        coordinator.inspect = { inspected = $0.path }
        coordinator.update(items: [offline, item("Local")], key: "/scan")
        let name = try XCTUnwrap(table.tableColumn(withIdentifier: .init("name")))
        let size = try XCTUnwrap(table.tableColumn(withIdentifier: .init("size")))
        let finder = try XCTUnwrap(table.tableColumn(withIdentifier: .init("finder")))
        let cell = try XCTUnwrap(coordinator.tableView(table, viewFor: name, row: 1) as? NativeFileCell)
        let amount = try XCTUnwrap(coordinator.tableView(table, viewFor: size, row: 1) as? NativeFileValueCell)
        let reveal = try XCTUnwrap(coordinator.tableView(table, viewFor: finder, row: 1) as? NativeFileActionButton)
        XCTAssertTrue(cell.detail.stringValue.contains("Online only"))
        XCTAssertEqual(amount.value.stringValue, "—")
        XCTAssertFalse(reveal.isEnabled)
        XCTAssertFalse(try XCTUnwrap(coordinator.menu(row: 1)).items.contains { $0.title == "Show in Finder" })
        table.selectRowIndexes(IndexSet(integer: 1), byExtendingSelection: false)
        XCTAssertTrue(coordinator.handleKey(try key(36)))
        XCTAssertEqual(inspected, offline.path)
        XCTAssertTrue(coordinator.handleKey(try key(49)))
        XCTAssertEqual(selected, [])
        XCTAssertEqual(PathDetailTarget(item: offline).recordedItem, offline)
        withExtendedLifetime(container) {}
    }

    func testReturnNavigatesWithoutAddingCleanupAndContextChangeDropsOnlyHighlight() throws {
        var selected: FilePathSet = ["/scan/A"]
        var opened: [String] = []
        var inspected: [String] = []
        let coordinator = NativeFileTableCoordinator(state: ExploreState(), selection: Binding(get: { selected }, set: { selected = $0 }))
        let container = NativeFileTable.makeContainer(coordinator: coordinator)
        let table = try XCTUnwrap(coordinator.table)
        coordinator.open = { opened.append($0) }
        coordinator.inspect = { inspected.append($0.path) }
        coordinator.update(items: [item("A", kind: "dir"), item("B")], key: "/scan")
        table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        XCTAssertTrue(coordinator.handleKey(try key(36)))
        XCTAssertEqual(opened, ["/scan/A"])
        table.selectRowIndexes(IndexSet(integer: 1), byExtendingSelection: false)
        XCTAssertTrue(coordinator.handleKey(try key(76)))
        XCTAssertEqual(inspected, ["/scan/B"])
        XCTAssertEqual(selected, ["/scan/A"])
        coordinator.update(items: [item("A")], key: "/scan/another")
        XCTAssertTrue(table.selectedRowIndexes.isEmpty)
        XCTAssertEqual(selected, ["/scan/A"])
        withExtendedLifetime(container) {}
    }

    func testDirectRowActionsUseExactPathsAndRespectRecordedAndUpdatingResults() throws {
        let archive = item("Archive", kind: "dir")
        let first = FileItem(path: "/scan/Archive/Preview.mov", name: "Preview.mov",
                             kind: "file", alloc: 2, bytes: 2, files: 1, modified: 1)
        let second = FileItem(path: "/scan/Delivery/Preview.mov", name: "Preview.mov",
                              kind: "file", alloc: 3, bytes: 3, files: 1, modified: 1)
        var selected = FilePathSet([second.path])
        var opened: [String] = []
        var inspected: [String] = []
        var live = true
        let state = ExploreState()
        state.tableSortColumn = "size"
        state.tableSortAscending = false
        let coordinator = NativeFileTableCoordinator(state: state, selection: Binding(get: { selected }, set: { selected = $0 }))
        let container = NativeFileTable.makeContainer(coordinator: coordinator)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 900, height: 540),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = container
        defer { window.contentView = nil }
        let table = try XCTUnwrap(coordinator.table)
        let actionColumn = table.column(withIdentifier: NSUserInterfaceItemIdentifier("open"))
        coordinator.open = { opened.append($0) }
        coordinator.inspect = { inspected.append($0.path) }
        coordinator.allowsLiveFileActions = { live }
        let items = [archive, first, second]
        coordinator.update(items: items, key: "/scan|list")
        window.layoutIfNeeded()
        container.layoutSubtreeIfNeeded()

        func button(at row: Int) throws -> NativeFileActionButton {
            try XCTUnwrap(table.view(atColumn: actionColumn, row: row, makeIfNecessary: true) as? NativeFileActionButton)
        }
        let firstDetails = try button(at: 1)
        let secondDetails = try button(at: 0)
        let folder = try button(at: 2)
        XCTAssertEqual(firstDetails.accessibilityLabel(), "Details for Preview.mov")
        XCTAssertEqual(firstDetails.accessibilityHelp(), first.path)
        XCTAssertEqual(secondDetails.accessibilityHelp(), second.path)
        XCTAssertEqual(folder.accessibilityLabel(), "Open folder Archive")
        firstDetails.performClick(nil)
        secondDetails.performClick(nil)
        folder.performClick(nil)
        XCTAssertEqual(inspected, [first.path, second.path])
        XCTAssertEqual(opened, [archive.path])
        XCTAssertEqual(selected, [second.path])

        let finder = try XCTUnwrap(table.view(atColumn: table.numberOfColumns - 1, row: 1,
                                              makeIfNecessary: true) as? NativeFileActionButton)
        live = false
        coordinator.update(items: items, key: "/scan|list")
        XCTAssertFalse(finder.isEnabled)
        XCTAssertTrue(firstDetails.isEnabled)
        firstDetails.performClick(nil)
        XCTAssertEqual(inspected.last, first.path)
        coordinator.setInteractive(false)
        XCTAssertFalse(firstDetails.isEnabled)
        firstDetails.performClick(nil)
        XCTAssertEqual(inspected.count, 3)
        coordinator.setInteractive(true)
        XCTAssertTrue(firstDetails.isEnabled)
    }

    func testOnlyTheCurrentRowsCheckboxCanToggleItsFile() throws {
        let a = item("A"), b = item("B")
        var checked = FilePathSet()
        let coordinator = NativeFileTableCoordinator(state: ExploreState(), selection: Binding(get: { checked }, set: { checked = $0 }))
        let container = NativeFileTable.makeContainer(coordinator: coordinator)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 850, height: 440),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = container
        defer { window.contentView = nil }
        let table = try XCTUnwrap(coordinator.table)
        coordinator.update(items: [a, b], key: "/scan")
        window.layoutIfNeeded()
        let cell = try XCTUnwrap(table.view(atColumn: 0, row: 0, makeIfNecessary: true) as? NativeFileCell)
        cell.check.filePath = b.path
        cell.check.performClick(nil)
        XCTAssertTrue(checked.isEmpty)
        cell.check.filePath = a.path
        cell.check.performClick(nil)
        XCTAssertEqual(checked, [a.path])
    }

    func testRuleProtectionUpdateRetiresAnOpenAddMenuAndKeepsOtherRowsSelectable() throws {
        var selected: FilePathSet = []
        let coordinator = NativeFileTableCoordinator(state: ExploreState(), selection: Binding(get: { selected }, set: { selected = $0 }))
        let container = NativeFileTable.makeContainer(coordinator: coordinator)
        let table = try XCTUnwrap(coordinator.table)
        coordinator.update(items: [item("A"), item("B")], key: "/scan")
        let oldMenu = try XCTUnwrap(coordinator.menu(row: 0))
        XCTAssertEqual(oldMenu.items.last?.title, "Add to cleanup")
        coordinator.update(items: [item("A", ruleProtection: "rule"), item("B")], key: "/scan")
        oldMenu.performActionForItem(at: oldMenu.items.count - 1)
        XCTAssertTrue(selected.isEmpty)
        let newMenu = try XCTUnwrap(coordinator.menu(row: 0))
        XCTAssertEqual(newMenu.items.last?.title, CleanupProtection.folderRule.title)
        table.selectRowIndexes(IndexSet(integersIn: 0..<2), byExtendingSelection: false)
        XCTAssertTrue(coordinator.handleKey(try key(49)))
        XCTAssertEqual(selected, ["/scan/B"])
        withExtendedLifetime(container) {}
    }

    func testRefreshedReadOnlyLocationCanBeInspectedAndRemovedFromDraft() throws {
        var selected: FilePathSet = ["/scan/A"]
        let coordinator = NativeFileTableCoordinator(state: ExploreState(), selection: Binding(get: { selected }, set: { selected = $0 }))
        let container = NativeFileTable.makeContainer(coordinator: coordinator)
        let table = try XCTUnwrap(coordinator.table)
        coordinator.update(items: [item("A"), item("B")], key: "/scan")
        coordinator.update(items: [item("A", readOnlyVolume: true), item("B")], key: "/scan")
        table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        XCTAssertTrue(coordinator.handleKey(try key(49)))
        XCTAssertTrue(selected.isEmpty)
        XCTAssertTrue(coordinator.handleKey(try key(49)))
        XCTAssertTrue(selected.isEmpty)
        let column = try XCTUnwrap(table.tableColumns.first)
        let cell = try XCTUnwrap(coordinator.tableView(table, viewFor: column, row: 0) as? NativeFileCell)
        XCTAssertTrue(cell.check.isHidden)
        XCTAssertFalse(cell.protectedMark.isHidden)
        XCTAssertTrue(cell.detail.stringValue.contains("Read-only disk"))
        XCTAssertEqual(coordinator.menu(row: 0)?.items.last?.title, "Kept · Read-only disk")
        var inspected: String?
        coordinator.inspect = { inspected = $0.path }
        XCTAssertTrue(coordinator.handleKey(try key(36)))
        XCTAssertEqual(inspected, "/scan/A")
        withExtendedLifetime(container) {}
    }

    func testContextActionUsesWholeHighlightedRangeAndAnOldMenuCannotSelectANewFolder() throws {
        var selected: FilePathSet = []
        let coordinator = NativeFileTableCoordinator(state: ExploreState(), selection: Binding(get: { selected }, set: { selected = $0 }))
        let container = NativeFileTable.makeContainer(coordinator: coordinator)
        let table = try XCTUnwrap(coordinator.table)
        coordinator.update(items: [item("A"), item("B"), item("C")], key: "/scan")
        table.selectRowIndexes(IndexSet(integersIn: 0..<2), byExtendingSelection: false)
        let menu = try XCTUnwrap(coordinator.menu(row: 1))
        XCTAssertEqual(menu.items.last?.title, "Add 2 items to cleanup")
        menu.performActionForItem(at: menu.items.count - 1)
        XCTAssertEqual(selected, ["/scan/A", "/scan/B"])
        let single = try XCTUnwrap(coordinator.menu(row: 2))
        XCTAssertEqual(table.selectedRowIndexes, IndexSet(integer: 2))
        XCTAssertEqual(single.items.last?.title, "Add to cleanup")
        coordinator.update(items: [item("New")], key: "/another")
        single.performActionForItem(at: single.items.count - 1)
        XCTAssertEqual(selected, ["/scan/A", "/scan/B"])
        withExtendedLifetime(container) {}
    }

    func testClosingDisconnectsCallbacksEvenWhileTheNativeViewIsRetained() throws {
        var owner: NSObject? = NSObject()
        weak var released = owner
        let coordinator = NativeFileTableCoordinator(state: ExploreState(), selection: Binding(get: { [captured = owner!] in _ = captured; return [] }, set: { _ in }))
        let container = NativeFileTable.makeContainer(coordinator: coordinator)
        coordinator.open = { [captured = owner!] _ in _ = captured }
        owner = nil
        XCTAssertNotNil(released)
        NativeFileTable.dismantleNSView(container, coordinator: coordinator)
        XCTAssertNil(released)
        XCTAssertNil(coordinator.table?.delegate)
        XCTAssertNil(coordinator.table?.keyHandler)
    }

    func testRetiredContextMenuCannotActOnAnOverlappingFileInTheNextResult() throws {
        var selected: FilePathSet = ["/elsewhere/keep"]
        var inspected: [String] = []
        var revealed: [String] = []
        let coordinator = NativeFileTableCoordinator(state: ExploreState(), selection: Binding(get: { selected }, set: { selected = $0 }))
        let container = NativeFileTable.makeContainer(coordinator: coordinator)
        coordinator.inspect = { inspected.append($0.path) }
        coordinator.reveal = { revealed.append($0) }
        coordinator.update(items: [item("A"), item("B")], key: "/scan|large")
        let old = try XCTUnwrap(coordinator.menu(row: 0))

        coordinator.update(items: [item("A")], key: "/scan|list")
        old.performActionForItem(at: 0)
        old.performActionForItem(at: 1)
        old.performActionForItem(at: old.items.count - 1)
        XCTAssertTrue(inspected.isEmpty)
        XCTAssertTrue(revealed.isEmpty)
        XCTAssertEqual(selected, ["/elsewhere/keep"])

        let current = try XCTUnwrap(coordinator.menu(row: 0))
        current.performActionForItem(at: 0)
        current.performActionForItem(at: 1)
        current.performActionForItem(at: current.items.count - 1)
        XCTAssertEqual(inspected, ["/scan/A"])
        XCTAssertEqual(revealed, ["/scan/A"])
        XCTAssertEqual(selected, ["/scan/A", "/elsewhere/keep"])
        withExtendedLifetime(container) {}
    }

    func testContextMenuPerformsTheDisplayedOperationIfSelectionChanges() throws {
        var selected: FilePathSet = ["/scan/A", "/elsewhere/keep"]
        let coordinator = NativeFileTableCoordinator(state: ExploreState(), selection: Binding(get: { selected }, set: { selected = $0 }))
        let container = NativeFileTable.makeContainer(coordinator: coordinator)
        coordinator.update(items: [item("A")], key: "/scan")

        let remove = try XCTUnwrap(coordinator.menu(row: 0))
        XCTAssertEqual(remove.items.last?.title, "Remove from cleanup")
        selected.remove("/scan/A")
        remove.performActionForItem(at: remove.items.count - 1)
        XCTAssertEqual(selected, ["/elsewhere/keep"])

        selected.remove("/scan/A")
        let add = try XCTUnwrap(coordinator.menu(row: 0))
        XCTAssertEqual(add.items.last?.title, "Add to cleanup")
        selected.insert("/scan/A")
        add.performActionForItem(at: add.items.count - 1)
        XCTAssertEqual(selected, ["/scan/A", "/elsewhere/keep"])
        withExtendedLifetime(container) {}
    }

    func testUpdatingDisablesNativeKeyboardMenusAndExistingMenuActions() throws {
        var selected: FilePathSet = []
        let coordinator = NativeFileTableCoordinator(state: ExploreState(), selection: Binding(get: { selected }, set: { selected = $0 }))
        let container = NativeFileTable.makeContainer(coordinator: coordinator)
        coordinator.update(items: [item("A")], key: "/scan")
        let menu = try XCTUnwrap(coordinator.menu(row: 0))
        coordinator.setInteractive(false)
        XCTAssertFalse(coordinator.table?.isEnabled ?? true)
        XCTAssertFalse(coordinator.handleKey(try key(49)))
        XCTAssertFalse(coordinator.handleKey(try key(36)))
        XCTAssertNil(coordinator.menu(row: 0))
        menu.performActionForItem(at: menu.items.count - 1)
        XCTAssertTrue(selected.isEmpty)
        coordinator.setInteractive(true)
        menu.performActionForItem(at: menu.items.count - 1)
        XCTAssertTrue(selected.isEmpty, "Enabling the table must not renew retired menu actions.")
        XCTAssertTrue(coordinator.handleKey(try key(49)))
        XCTAssertEqual(selected, ["/scan/A"])
        withExtendedLifetime(container) {}
    }
}
