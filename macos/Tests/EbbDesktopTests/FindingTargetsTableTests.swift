import AppKit
import EbbCore
import Testing
@testable import EbbDesktop

@MainActor
struct FindingTargetsTableTests {
    @Test func allTargetsRemainAccessibleWithStableScrollAcrossMetadataRefresh() throws {
        let targets = (0..<6000).map { Target(path: "/Users/sample/Preview-\($0)", bytes: UInt64($0), alloc: UInt64($0)) }
        let owner = FindingTargetsCoordinator()
        let scroll = FindingTargetsTable.makeScrollView(coordinator: owner)
        defer { FindingTargetsTable.dismantleNSView(scroll, coordinator: owner) }
        scroll.frame = NSRect(x: 0, y: 0, width: 690, height: 300)
        let table = try #require(owner.table)
        owner.update(targets, key: "previews")
        scroll.layoutSubtreeIfNeeded(); table.layoutSubtreeIfNeeded()
        #expect(table.numberOfRows == 6000)
        table.selectRowIndexes(IndexSet(integer: 5999), byExtendingSelection: false)
        scroll.contentView.scroll(to: NSPoint(x: 0, y: 1000)); scroll.reflectScrolledClipView(scroll.contentView)
        let origin = scroll.contentView.bounds.minY
        owner.update(targets + [Target(path: "/Users/sample/extra", bytes: 1, alloc: 1)], key: "previews")
        scroll.layoutSubtreeIfNeeded(); table.layoutSubtreeIfNeeded()
        #expect(table.numberOfRows == 6001)
        #expect(table.selectedRow == 5999)
        #expect(abs(scroll.contentView.bounds.minY - origin) < 0.5)
    }

    @Test func retainedFinderControlKeepsItsPathAndCannotActAfterRemovalOrTeardown() throws {
        let first = Target(path: "/Users/sample/first", bytes: 1, alloc: 1)
        let second = Target(path: "/Users/sample/second", bytes: 2, alloc: 2)
        let owner = FindingTargetsCoordinator()
        let scroll = FindingTargetsTable.makeScrollView(coordinator: owner)
        var shown: [String] = []
        owner.reveal = { shown.append($0) }
        let table = try #require(owner.table)
        owner.update([first, second], key: "previews")
        let cell = try #require(owner.tableView(table, viewFor: table.tableColumns[2], row: 0) as? FindingRevealCell)
        owner.update([second, first], key: "previews")
        cell.button.performClick(nil)
        #expect(shown == [first.path], "A stale row number must never reveal the replacement row")
        owner.reveal = nil
        cell.button.performClick(nil)
        #expect(shown == [first.path])
        #expect(owner.menu(row: 0)?.items.map(\.title) == ["Copy location"])
        owner.reveal = { shown.append($0) }
        owner.setInteractive(false)
        cell.button.performClick(nil)
        #expect(shown == [first.path])
        owner.setInteractive(true)
        owner.update([second], key: "previews")
        cell.button.performClick(nil)
        #expect(shown == [first.path])
        FindingTargetsTable.dismantleNSView(scroll, coordinator: owner)
        owner.update([first], key: "previews")
        cell.button.performClick(nil)
        #expect(shown == [first.path])
        #expect(table.delegate == nil && table.dataSource == nil)
        #expect(table.keyHandler == nil && table.contextMenuProvider == nil)
    }
}
