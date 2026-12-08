import AppKit
import EbbCore
import XCTest
@testable import EbbDesktop

@MainActor
final class DuplicateCopyRowLayoutTests: XCTestCase {
    func testNarrowRowsShowDifferentBranchesForIdenticalNamesAndFolders() throws {
        let root = "/scan"
        let leaf = "Harbor exhibition program and design archive.pdf"
        let paths = ["North Studio", "South Studio"].map { "\(root)/Deliverables/\($0)/Archive/Exports/\(leaf)" }
        let group = DuplicateGroup(size: 4_000_000, copies: paths.map { .init(path: $0, mtime: 1_700_000_000, bytes: 4_000_000) })

        for grouped in [false, true] {
            let choices = DuplicateChoices()
            let coordinator = DuplicateOutlineCoordinator(choices: choices)
            coordinator.showsGroups = grouped
            coordinator.supportsCopyReview = true
            coordinator.canChangeCopyReview = true
            var revealed: [String] = []
            coordinator.reveal = { revealed.append($0) }
            let scroll = DuplicateFilesOutline.makeScrollView(coordinator: coordinator)
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 512, height: 300),
                                  styleMask: [.borderless], backing: .buffered, defer: false)
            window.contentView = scroll
            defer { window.contentView = nil }
            coordinator.update([group], root: root)
            window.layoutIfNeeded(); scroll.layoutSubtreeIfNeeded()
            let table = try XCTUnwrap(coordinator.table)
            let offset = grouped ? 1 : 0
            let cells = try (0..<paths.count).map {
                try XCTUnwrap(table.view(atColumn: 0, row: $0 + offset, makeIfNecessary: false) as? DuplicateCopyRowCell)
            }
            for (index, cell) in cells.enumerated() {
                let branch = index == 0 ? "North Studio" : "South Studio"
                let location = cell.nameCell.location
                let full = branch + " › … › Exports"
                XCTAssertEqual(location.stringValue, location.singleLineWidth(for: full) <= location.bounds.width ? full : branch)
                XCTAssertLessThanOrEqual(location.singleLineWidth(), location.bounds.width)
                XCTAssertTrue(cell.nameCell.symbol.isHidden)
                XCTAssertEqual(cell.nameCell.toolTip, paths[index])
                XCTAssertEqual(cell.finderCell.button.accessibilityHelp(), paths[index])
            }
            cells[1].finderCell.button.performClick(nil)
            XCTAssertEqual(revealed, [paths[1]])
            cells[1].keepCell.button.performClick(nil)
            XCTAssertEqual(choices.kept[group.id], paths[1])
            XCTAssertTrue(choices.leftCopies.isEmpty)

            coordinator.canChangeKeeper = false
            coordinator.reveal = nil
            coordinator.update([group], root: root)
            XCTAssertFalse(cells[0].keepCell.button.isEnabled)
            XCTAssertFalse(cells[0].finderCell.button.isEnabled)
            let menu = try XCTUnwrap(coordinator.menu(row: offset))
            XCTAssertFalse(try XCTUnwrap(menu.item(withTitle: "Keep this copy")).isEnabled)
            XCTAssertTrue(try XCTUnwrap(menu.item(withTitle: "Copy location")).isEnabled)
            XCTAssertFalse(try XCTUnwrap(menu.item(withTitle: "Show in Finder")).isEnabled)
            table.selectRowIndexes(IndexSet(integer: offset), byExtendingSelection: false)
            coordinator.keepCurrent()
            XCTAssertEqual(choices.kept[group.id], paths[1])
            XCTAssertEqual(revealed, [paths[1]])
            coordinator.canChangeKeeper = true
            coordinator.reveal = { revealed.append($0) }
            coordinator.update([group], root: root)
            XCTAssertTrue(cells[0].keepCell.button.isEnabled)
            XCTAssertTrue(cells[0].finderCell.button.isEnabled)

            window.setContentSize(CGSize(width: 760, height: 300))
            window.layoutIfNeeded(); scroll.layoutSubtreeIfNeeded()
            let widened = try XCTUnwrap(table.view(atColumn: 0, row: offset + 1, makeIfNecessary: false) as? DuplicateCopyRowCell)
            XCTAssertTrue(widened === cells[1])
            XCTAssertFalse(widened.nameCell.symbol.isHidden)
            XCTAssertEqual(widened.nameCell.location.stringValue, "South Studio › … › Exports")
        }
    }

    func testAllCopyControlsRemainTogetherThroughRepeatedViewportResizes() throws {
        let choices = DuplicateChoices()
        let coordinator = DuplicateOutlineCoordinator(choices: choices)
        coordinator.showsGroups = false
        let scroll = DuplicateFilesOutline.makeScrollView(coordinator: coordinator)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 1060, height: 300), styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = scroll
        defer { window.contentView = nil }
        let group = DuplicateGroup(size: 4_000_000, copies: [
            .init(path: "/scan/Originals/A long photograph — İstanbul 東京.png", mtime: 1_700_000_000, bytes: 3_000_000),
            .init(path: "/scan/Archive/A long photograph — İstanbul 東京.png", mtime: 1_700_000_100, bytes: 4_000_000)])
        coordinator.update([group], root: "/scan")
        window.layoutIfNeeded(); scroll.layoutSubtreeIfNeeded()
        let table = try XCTUnwrap(coordinator.table)
        let original = try XCTUnwrap(table.view(atColumn: 0, row: 1, makeIfNecessary: false) as? DuplicateCopyRowCell)
        for width in [720.0, 1060, 600, 1060, 720] {
            window.setContentSize(CGSize(width: width, height: 300))
            window.layoutIfNeeded(); scroll.layoutSubtreeIfNeeded()
            let current = try XCTUnwrap(table.view(atColumn: 0, row: 1, makeIfNecessary: false) as? DuplicateCopyRowCell)
            XCTAssertTrue(current === original, "Resizing must preserve the row and its action identity")
            var trailing: CGFloat = 0
            for child in [current.nameCell, current.metadataCell, current.keepCell, current.finderCell] {
                XCTAssertTrue(current.bounds.contains(child.frame))
                XCTAssertGreaterThanOrEqual(child.frame.minX, trailing)
                XCTAssertFalse(child.visibleRect.isEmpty)
                trailing = child.frame.maxX
            }
            for action in [current.keepCell, current.finderCell] {
                XCTAssertTrue(action.bounds.contains(action.button.frame))
                XCTAssertFalse(action.button.visibleRect.isEmpty)
            }
            let amount = current.metadataCell.size
            let full = "4 MB recoverable"
            XCTAssertEqual(amount.stringValue, amount.singleLineWidth(for: full) <= amount.bounds.width ? full : "4 MB")
            XCTAssertTrue(current.metadataCell.toolTip?.contains(full) == true)
            XCTAssertEqual(current.nameCell.toolTip, group.copies[1].path)
            XCTAssertTrue(choices.kept.isEmpty)
        }
        original.keepCell.button.performClick(nil)
        XCTAssertEqual(choices.kept[group.id], group.copies[1].path)
        XCTAssertEqual(group.extraPaths(keeping: choices.kept[group.id]), [group.copies[0].path])
    }
}
