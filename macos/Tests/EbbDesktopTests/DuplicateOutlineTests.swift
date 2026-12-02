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

    func testCopyScopeVirtualizesLargeListsAndRetiresRowsOutsideTheCurrentView() throws {
        let choices = DuplicateChoices()
        let coordinator = DuplicateOutlineCoordinator(choices: choices)
        coordinator.showsGroups = false
        let scroll = DuplicateFilesOutline.makeScrollView(coordinator: coordinator)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 960, height: 420),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = scroll
        defer { window.contentView = nil }
        let match = group(1, copies: 2_000)
        let keeper = try XCTUnwrap(match.copyToKeep(preferred: nil))
        let left = Set(match.copies[500..<1_000].map(\.path))
        let review = DuplicateCopyListFilter(scope: .inReview, keeper: keeper.path, leftInPlace: left, matchSkipped: false)
        coordinator.update([match], copyListFilter: review)
        window.layoutIfNeeded()
        scroll.layoutSubtreeIfNeeded()
        let table = try XCTUnwrap(coordinator.table)
        table.layoutSubtreeIfNeeded()
        XCTAssertEqual(table.numberOfRows, 1_499)
        XCTAssertNil(table.rowView(atRow: 500, makeIfNecessary: false))
        let last = try XCTUnwrap(table.item(atRow: 1_498) as? DuplicateOutlineNode)
        XCTAssertEqual(last.rowIdentity, .copy(group: match.id, path: match.copies[1_999].path))

        let staying = DuplicateCopyListFilter(scope: .staying, keeper: keeper.path, leftInPlace: left, matchSkipped: false)
        coordinator.update([match], copyListFilter: staying)
        scroll.layoutSubtreeIfNeeded()
        table.layoutSubtreeIfNeeded()
        XCTAssertEqual(table.numberOfRows, 501)
        XCTAssertNil(table.rowView(atRow: 250, makeIfNecessary: false))
        coordinator.keep(last)
        XCTAssertNil(choices.kept[match.id], "A row that disappeared with the prior scope cannot change the draft")
        let first = try XCTUnwrap(table.item(atRow: 0) as? DuplicateOutlineNode)
        XCTAssertEqual(first.rowIdentity, .copy(group: match.id, path: keeper.path))
    }

    func testEditingAllCopiesKeepsTheReadingPositionAndTheSameNativeRows() throws {
        let choices = DuplicateChoices()
        let coordinator = DuplicateOutlineCoordinator(choices: choices)
        coordinator.showsGroups = false
        coordinator.supportsCopyReview = true
        coordinator.canChangeCopyReview = true
        let scroll = DuplicateFilesOutline.makeScrollView(coordinator: coordinator)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 950, height: 420),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = scroll
        defer { window.contentView = nil }
        let match = group(8, copies: 2_400)
        let target = match.copies[1000].path
        func present(_ scope: DuplicateCopyListScope) {
            coordinator.update([match], copyListFilter: .init(scope: scope,
                keeper: choices.kept[match.id] ?? match.copies[0].path,
                leftInPlace: choices.leftCopies[match.id] ?? [], matchSkipped: false))
            window.layoutIfNeeded()
            scroll.layoutSubtreeIfNeeded()
        }
        present(.all)
        let table = try XCTUnwrap(coordinator.table)
        table.scrollRowToVisible(1000)
        table.selectRowIndexes([1000], byExtendingSelection: false)
        table.layoutSubtreeIfNeeded()
        let origin = scroll.contentView.bounds.origin
        let node = try XCTUnwrap(table.item(atRow: 1000) as? DuplicateOutlineNode)
        let cell = try XCTUnwrap(table.view(atColumn: 0, row: 1000, makeIfNecessary: true) as? DuplicateCopyRowCell)
        choices.includeCopy(false, path: target, in: match, revision: choices.resultRevision)
        present(.all)
        XCTAssertTrue(table.item(atRow: 1000) as? DuplicateOutlineNode === node)
        XCTAssertTrue(table.view(atColumn: 0, row: 1000, makeIfNecessary: false) === cell)
        XCTAssertEqual(cell.reviewCell.button.state, .off)
        XCTAssertEqual(table.selectedRow, 1000)
        XCTAssertEqual(scroll.contentView.bounds.origin, origin)
        coordinator.keep(node)
        present(.all)
        XCTAssertEqual(choices.kept[match.id], target)
        XCTAssertEqual(cell.keepCell.button.state, .on)
        XCTAssertFalse(cell.reviewCell.button.isEnabled)
        XCTAssertEqual(scroll.contentView.bounds.origin, origin)

        present(.inReview)
        XCTAssertEqual(table.numberOfRows, 2_399)
        XCTAssertEqual((table.item(atRow: 1000) as? DuplicateOutlineNode)?.rowIdentity,
                       .copy(group: match.id, path: match.copies[1001].path))
        present(.staying)
        XCTAssertEqual(table.numberOfRows, 1)
        XCTAssertEqual((table.item(atRow: 0) as? DuplicateOutlineNode)?.rowIdentity, .copy(group: match.id, path: target))
    }

    func testFolderCaptionsKeepUniqueBranchesAndSeparatePOSIXPathComponents() throws {
        let paths = ["/Photos/A/Exports/Final/one.png", "/Photos/B/Exports/Final/two.png",
                     "/Photos/B/Other/Final/three.png"]
        let folders = try XCTUnwrap(DistinctFileFolders(paths))
        XCTAssertEqual(paths.map { folders.caption(for: $0).title }, DistinctFileFolders.labels(for: paths))
        XCTAssertEqual(paths.map { folders.caption(for: $0).compact }, ["A", nil, nil])
        XCTAssertEqual(DistinctFileFolders.labels(for: ["/Photos/A/a", "/Photos/A/child/b"]), ["A", "A › child"])
        XCTAssertEqual(DistinctFileFolders.labels(for: ["/Photos/a", "/Photos/b"]), [])
        XCTAssertEqual(DistinctFileFolders.labels(for: ["/one", "/Photos/\u{301}Album/file"]),
                       ["/", "Photos › \u{301}Album"])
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
        let cell = try XCTUnwrap(coordinator.outlineView(table, viewFor: table.tableColumns[0], item: table.item(atRow: 5)!) as? DuplicateCopyRowCell).keepCell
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

    func testLargeSearchOpensOnlyRequestedGroupsAndRestoresThemAcrossFiltersAndRemounts() throws {
        let choices = DuplicateChoices()
        let coordinator = DuplicateOutlineCoordinator(choices: choices)
        coordinator.startsCollapsed = true
        let scroll = DuplicateFilesOutline.makeScrollView(coordinator: coordinator)
        scroll.frame = CGRect(x: 0, y: 0, width: 1000, height: 500)
        let groups = (0..<140).map { group($0, copies: 3) }
        let first = groups[0]
        coordinator.update(groups)
        let table = try XCTUnwrap(coordinator.table)
        XCTAssertEqual(table.numberOfRows, 140)

        let node = try XCTUnwrap(table.item(atRow: 0))
        XCTAssertTrue(table.isExpandable(node))
        table.expandItem(node)
        XCTAssertEqual(table.numberOfRows, 143)
        XCTAssertEqual(choices.expandedGroups, [first.id])
        let copy = try XCTUnwrap(table.item(atRow: 3) as? DuplicateOutlineNode)
        coordinator.keep(copy)
        XCTAssertEqual(choices.kept[first.id], first.copies[2].path)

        coordinator.update(Array(groups.suffix(3)))
        XCTAssertEqual(table.numberOfRows, 3)
        XCTAssertEqual(choices.expandedGroups, [first.id])
        coordinator.update(groups)
        XCTAssertEqual(table.numberOfRows, 143)
        XCTAssertEqual(choices.kept[first.id], first.copies[2].path)

        let restored = DuplicateOutlineCoordinator(choices: choices)
        restored.startsCollapsed = true
        let restoredScroll = DuplicateFilesOutline.makeScrollView(coordinator: restored)
        restored.update(groups)
        let restoredTable = try XCTUnwrap(restoredScroll.documentView as? DuplicateOutlineView)
        XCTAssertEqual(restoredTable.numberOfRows, 143)
        restoredTable.collapseItem(restoredTable.item(atRow: 0))
        XCTAssertEqual(restoredTable.numberOfRows, 140)
        XCTAssertTrue(choices.expandedGroups.isEmpty)
        XCTAssertEqual(choices.collapsedGroups, [first.id])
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
        let cell = try XCTUnwrap(coordinator.outlineView(table, viewFor: table.tableColumns[0], item: table.item(atRow: 1)!) as? DuplicateCopyRowCell).keepCell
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
        let cell = try XCTUnwrap(coordinator.outlineView(table, viewFor: table.tableColumns[0], item: table.item(atRow: 1)!) as? DuplicateCopyRowCell).nameCell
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
        let first = try XCTUnwrap(table.view(atColumn: 0, row: 1, makeIfNecessary: true) as? DuplicateCopyRowCell).keepCell
        let second = try XCTUnwrap(table.view(atColumn: 0, row: 2, makeIfNecessary: true) as? DuplicateCopyRowCell).keepCell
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
