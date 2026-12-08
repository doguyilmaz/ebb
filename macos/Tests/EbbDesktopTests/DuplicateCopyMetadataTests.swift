import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class DuplicateCopyMetadataTests: XCTestCase {
    override class func setUp() {
        super.setUp()
        UserDefaults.standard.register(defaults: ["duplicates.comparison": true])
    }

    func testCopyMetadataFitsAlongsideKeepActionsWithoutChoosingByDateOrSize() throws {
        let copies = [
            DuplicateCopy(path: "/SampleDisk/Originals/Long project report — İstanbul 東京.pdf", mtime: 1_700_000_000, bytes: 1_000_000),
            DuplicateCopy(path: "/SampleDisk/Archive/Long project report — İstanbul 東京.pdf", mtime: 1_800_000_000, bytes: 2_000_000)
        ]
        let group = DuplicateGroup(size: 4_000_000, copies: copies)
        for dark in [false, true] {
            for width in [1112.0, 1292.0] {
                let store = try OverviewFixture.store(); store.section = .duplicates
                store.duplicates = DuplicatesState(result: .init(root: "/SampleDisk", time: "recorded", groups: [group], verification: "stable-files-v1"))
                let (host, window) = AppLibraryFixture.mount(DuplicatesView(store: store)
                    .buttonStyle(EbbButtonStyle()).environment(\.colorScheme, dark ? .dark : .light)
                    .background(EbbTheme.paper), size: CGSize(width: width, height: 704))
                defer { window.contentView = nil }
                window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                host.layoutSubtreeIfNeeded()
                let table = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateOutlineView }.first)
                XCTAssertLessThanOrEqual(table.rect(ofColumn: table.numberOfColumns - 1).maxX, table.visibleRect.maxX + 1)
                let priorSelection = store.duplicates?.result?.removalSelection(keeping: store.duplicateChoices.kept)
                for row in copies.indices {
                    let copyRow = try XCTUnwrap(table.view(atColumn: 0, row: row, makeIfNecessary: false) as? DuplicateCopyRowCell)
                    let metadata = copyRow.metadataCell
                    XCTAssertEqual(metadata.size.stringValue, row == 0 ? "" : DiskFormat.bytes(copies[row].bytes) + " recoverable")
                    XCTAssertEqual(metadata.size.isHidden, row == 0)
                    XCTAssertEqual(metadata.modified.stringValue, DiskFormat.fileDate(copies[row].mtime))
                    XCTAssertEqual(metadata.modified.accessibilityValue() as? String,
                        DiskFormat.dateWithSeconds(Date(timeIntervalSince1970: Double(copies[row].mtime))))
                    XCTAssertEqual(metadata.size.accessibilityLabel(), "Recoverable space")
                    XCTAssertTrue(metadata.modified.toolTip?.contains(":") == true, "The tooltip includes the recorded time as well as the displayed day")
                    XCTAssertTrue(metadata.toolTip?.contains(copies[row].path) == true)
                    for field in [metadata.size, metadata.modified] where !field.isHidden {
                        XCTAssertTrue(metadata.bounds.contains(field.frame), "metadata=\(metadata.bounds) field=\(field.frame)")
                        XCTAssertGreaterThanOrEqual(field.frame.width, ceil((field.stringValue as NSString).size(withAttributes: [.font: field.font!]).width))
                        XCTAssertFalse(field.visibleRect.isEmpty)
                    }
                    let action = copyRow.keepCell
                    XCTAssertFalse(action.button.visibleRect.isEmpty)
                    XCTAssertTrue(host.bounds.contains(action.button.convert(action.button.bounds, to: host)))
                }
                XCTAssertEqual(store.duplicates?.result?.removalSelection(keeping: store.duplicateChoices.kept), priorSelection)
                XCTAssertTrue(store.duplicateChoices.kept.isEmpty, "Showing metadata must not change the keeper")
                let first = try XCTUnwrap(table.view(atColumn: 0, row: 0, makeIfNecessary: false) as? DuplicateCopyRowCell)
                let second = try XCTUnwrap(table.view(atColumn: 0, row: 1, makeIfNecessary: false) as? DuplicateCopyRowCell)
                second.keepCell.button.performClick(nil)
                XCTAssertEqual(store.duplicateChoices.kept[group.id], copies[1].path, "The explicit Keep action must remain wired to the correct copy")
                XCTAssertEqual(first.metadataCell.size.stringValue, "1 MB recoverable")
                XCTAssertFalse(first.metadataCell.size.isHidden)
                XCTAssertTrue(second.metadataCell.size.isHidden)
                XCTAssertNil(second.metadataCell.size.toolTip)
                XCTAssertEqual(group.extraBytes(keeping: store.duplicateChoices.kept[group.id]), 1_000_000)
            }
        }
    }

    func testUnavailableDateAndZeroAllocationRemainTruthfulWhenACellIsReused() {
        let cell = DuplicateCopyMetadataCell()
        cell.configure(.init(path: "/scan/older.pdf", mtime: 1_700_000_000, bytes: 1_000_000), disposition: .keeper)
        cell.configure(.init(path: "/scan/sparse.pdf", mtime: 0, bytes: 0), disposition: .proposed)
        XCTAssertEqual(cell.size.stringValue, "0 B recoverable")
        XCTAssertFalse(cell.size.isHidden)
        XCTAssertEqual(cell.modified.stringValue, "—")
        XCTAssertEqual(cell.modified.toolTip, "Modified: Not recorded")
        XCTAssertEqual(cell.modified.accessibilityValue() as? String, "Not recorded")
        XCTAssertFalse(cell.toolTip?.contains("older.pdf") == true)
        XCTAssertTrue(cell.toolTip?.contains("sparse.pdf") == true)
    }
}
