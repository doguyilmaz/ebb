import AppKit
import EbbCore
import XCTest
@testable import EbbDesktop

@MainActor
final class DuplicateCopyRowLayoutTests: XCTestCase {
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
            XCTAssertEqual(current.metadataCell.size.stringValue, "4 MB recoverable")
            XCTAssertEqual(current.nameCell.toolTip, group.copies[1].path)
            XCTAssertTrue(choices.kept.isEmpty)
        }
        original.keepCell.button.performClick(nil)
        XCTAssertEqual(choices.kept[group.id], group.copies[1].path)
        XCTAssertEqual(group.extraPaths(keeping: choices.kept[group.id]), [group.copies[0].path])
    }
}
