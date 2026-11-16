import AppKit
import EbbCore
import XCTest
@testable import EbbDesktop

@MainActor
final class DuplicateOutlineTests: XCTestCase {
    private func group(_ id: Int, copies: Int) -> DuplicateGroup {
        DuplicateGroup(size: 1_048_576, copies: (0..<copies).map {
            DuplicateCopy(path: "/scan/Client Archives/Project \(id)-\($0)/Q3 Board Deck — FINAL (revised) v12 [approved by legal].pdf", bytes: UInt64($0 + 1))
        })
    }

    func testLargeSingleGroupRemainsCompleteWithOnlyVisibleRowsMaterialized() throws {
        let choices = DuplicateChoices()
        let coordinator = DuplicateOutlineCoordinator(choices: choices)
        let scroll = DuplicateFilesOutline.makeScrollView(coordinator: coordinator)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 1000, height: 500), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = scroll
        let group = group(1, copies: 2000)
        coordinator.update([group])
        window.layoutIfNeeded()
        scroll.layoutSubtreeIfNeeded()
        let table = try XCTUnwrap(coordinator.table)
        table.layoutSubtreeIfNeeded()
        XCTAssertEqual(table.numberOfRows, 2001)
        XCTAssertNil(table.rowView(atRow: 1000, makeIfNecessary: false), "The middle of a 2,000-copy group must not create offscreen row views")
        table.scrollRowToVisible(2000)
        scroll.layoutSubtreeIfNeeded()
        table.layoutSubtreeIfNeeded()
        let last = try XCTUnwrap(table.item(atRow: 2000) as? DuplicateOutlineNode)
        coordinator.keep(last)
        XCTAssertEqual(choices.kept[group.id], group.copies.last?.path)
        XCTAssertEqual(group.extraPaths(keeping: choices.kept[group.id]).count, 1999)
        XCTAssertFalse(group.extraPaths(keeping: choices.kept[group.id]).contains(group.copies.last!.path))
        XCTAssertNil(table.rowView(atRow: 1000, makeIfNecessary: false))
        window.contentView = nil
    }

    func testKeepChangesRetainTheVisibleCellsAndScrollPosition() throws {
        let choices = DuplicateChoices()
        let coordinator = DuplicateOutlineCoordinator(choices: choices)
        let scroll = DuplicateFilesOutline.makeScrollView(coordinator: coordinator)
        scroll.frame = CGRect(x: 0, y: 0, width: 1000, height: 500)
        let group = group(1, copies: 100)
        coordinator.update([group])
        scroll.layoutSubtreeIfNeeded()
        let table = try XCTUnwrap(coordinator.table)
        table.scrollRowToVisible(80)
        let before = scroll.contentView.bounds.origin
        let cell = try XCTUnwrap(table.view(atColumn: 0, row: 80, makeIfNecessary: true))
        let copy = try XCTUnwrap(table.item(atRow: 80) as? DuplicateOutlineNode)
        coordinator.keep(copy)
        coordinator.update([group])
        XCTAssertEqual(scroll.contentView.bounds.origin, before)
        XCTAssertTrue(table.view(atColumn: 0, row: 80, makeIfNecessary: false) === cell)
        XCTAssertEqual(choices.kept[group.id], group.copies[79].path)
    }

    func testCollapsedGroupsPersistAndAReusedButtonKeepsItsFileIdentity() throws {
        let choices = DuplicateChoices()
        let coordinator = DuplicateOutlineCoordinator(choices: choices)
        let scroll = DuplicateFilesOutline.makeScrollView(coordinator: coordinator)
        scroll.frame = CGRect(x: 0, y: 0, width: 1000, height: 500)
        let first = group(1, copies: 2), second = group(2, copies: 2)
        coordinator.update([first, second])
        let table = try XCTUnwrap(coordinator.table)
        let cell = try XCTUnwrap(coordinator.outlineView(table, viewFor: table.tableColumns[table.column(withIdentifier: .init("keep"))], item: table.item(atRow: 5)!) as? DuplicateActionCell)
        table.collapseItem(table.item(atRow: 0))
        cell.button.performClick(nil)
        XCTAssertEqual(choices.kept[second.id], second.copies[1].path)
        XCTAssertNil(choices.kept[first.id])
        XCTAssertTrue(choices.collapsedGroups.contains(first.id))
        let restored = DuplicateOutlineCoordinator(choices: choices)
        let restoredScroll = DuplicateFilesOutline.makeScrollView(coordinator: restored)
        restored.update([first, second])
        XCTAssertEqual(restored.table?.numberOfRows, 4)
        XCTAssertNotNil(restoredScroll.documentView)
    }

    func testRefreshedCopyListUsesAVisibleFallbackAndRejectsAnOldCellAction() throws {
        let choices = DuplicateChoices()
        let coordinator = DuplicateOutlineCoordinator(choices: choices)
        let scroll = DuplicateFilesOutline.makeScrollView(coordinator: coordinator)
        scroll.frame = CGRect(x: 0, y: 0, width: 1000, height: 500)
        let original = group(1, copies: 3)
        choices.kept[original.id] = original.copies[2].path
        coordinator.update([original])
        let table = try XCTUnwrap(coordinator.table)
        let old = try XCTUnwrap(table.item(atRow: 3) as? DuplicateOutlineNode)
        let refreshed = DuplicateGroup(size: original.size, copies: Array(original.copies.prefix(2)))
        coordinator.update([refreshed])
        let cell = try XCTUnwrap(coordinator.outlineView(table, viewFor: table.tableColumns[table.column(withIdentifier: .init("keep"))], item: table.item(atRow: 1)!) as? DuplicateActionCell)
        XCTAssertEqual(cell.button.state, .on)
        coordinator.keep(old)
        XCTAssertEqual(choices.kept[original.id], original.copies[2].path, "An obsolete action must not rewrite current choices")
        XCTAssertEqual(refreshed.extraPaths(keeping: choices.kept[original.id]), [original.copies[1].path])
    }

    func testEmptyDataRemovesOldRowsAndLongNamesKeepTheirCompleteLocation() throws {
        let choices = DuplicateChoices()
        let coordinator = DuplicateOutlineCoordinator(choices: choices)
        let scroll = DuplicateFilesOutline.makeScrollView(coordinator: coordinator)
        scroll.frame = CGRect(x: 0, y: 0, width: 650, height: 500)
        let group = group(1, copies: 2)
        coordinator.update([group])
        let table = try XCTUnwrap(coordinator.table)
        let cell = try XCTUnwrap(coordinator.outlineView(table, viewFor: table.tableColumns[0], item: table.item(atRow: 1)!) as? DuplicateFileNameCell)
        XCTAssertEqual(cell.toolTip, group.copies[0].path)
        XCTAssertEqual(cell.name.stringValue, URL(fileURLWithPath: group.copies[0].path).lastPathComponent)
        coordinator.update([])
        XCTAssertEqual(table.numberOfRows, 0)
    }

    func testClearedKeepChoiceImmediatelyMatchesTheVisibleControlsAndPlan() throws {
        let choices = DuplicateChoices()
        let coordinator = DuplicateOutlineCoordinator(choices: choices)
        let scroll = DuplicateFilesOutline.makeScrollView(coordinator: coordinator)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 1000, height: 500), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = scroll
        defer { window.contentView = nil }
        let group = group(1, copies: 2)
        choices.kept[group.id] = group.copies[1].path
        coordinator.update([group])
        window.layoutIfNeeded()
        scroll.layoutSubtreeIfNeeded()
        let table = try XCTUnwrap(coordinator.table)
        table.layoutSubtreeIfNeeded()
        let first = try XCTUnwrap(table.view(atColumn: table.column(withIdentifier: .init("keep")), row: 1, makeIfNecessary: true) as? DuplicateActionCell)
        let second = try XCTUnwrap(table.view(atColumn: table.column(withIdentifier: .init("keep")), row: 2, makeIfNecessary: true) as? DuplicateActionCell)
        XCTAssertEqual(second.button.state, .on)

        // A new result can clear choices after AppKit has already received
        // the unchanged group list. The visible Keep must change immediately.
        choices.kept.removeAll()

        let result = DuplicateResult(root: "/scan", time: "new-search", groups: [group])
        XCTAssertEqual(result.removalSelection(keeping: choices.kept).keepPaths, [group.copies[0].path])
        XCTAssertEqual(first.button.state, .on)
        XCTAssertEqual(second.button.state, .off)
    }
}
