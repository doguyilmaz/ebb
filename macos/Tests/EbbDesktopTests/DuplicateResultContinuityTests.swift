import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class DuplicateResultContinuityTests: XCTestCase {
    func testCompletedRefreshRetainsNativeMatchingListAndItsReadingPosition() async throws {
        let store = try OverviewFixture.store(); store.section = .duplicates
        let groups = (0..<40).map { index in
            DuplicateGroup(size: UInt64(4_000_000 + index), copies: [
                .init(path: "/SampleDisk/Originals/Photo-\(index).png"),
                .init(path: "/SampleDisk/Archive/Photo-\(index).png")])
        }
        store.duplicates = DuplicatesState(result: .init(root: "/SampleDisk", time: "before", groups: groups, verification: "stable-files-v1"))
        let (host, window) = AppLibraryFixture.mount(DuplicatesView(store: store).buttonStyle(EbbButtonStyle()))
        defer { window.contentView = nil }
        let original = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateMatchScrollView }.first)
        original.contentView.scroll(to: NSPoint(x: 0, y: 800)); original.reflectScrolledClipView(original.contentView)
        host.layoutSubtreeIfNeeded()
        let position = original.contentView.bounds.origin
        XCTAssertGreaterThan(position.y, 500)
        let table = try XCTUnwrap(original.documentView as? NSTableView)
        store.duplicateChoices.kept[groups[0].id] = groups[0].copies[1].path
        host.layoutSubtreeIfNeeded()
        store.duplicates = DuplicatesState(result: .init(root: "/SampleDisk", time: "after", groups: groups, verification: "stable-files-v1"))
        host.layoutSubtreeIfNeeded()
        let current = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateMatchScrollView }.first)
        XCTAssertTrue(current === original, "New results must not tear down the entire native workspace")
        XCTAssertTrue(current.documentView === table)
        XCTAssertEqual(current.contentView.bounds.origin.y, position.y, accuracy: 1, "Finishing a search must not send the reader to the first match")
        XCTAssertEqual((current.documentView as? NSTableView)?.numberOfRows, 40)
        XCTAssertTrue(store.duplicateChoices.kept.isEmpty, "Retained presentation does not carry removal choices into a new result")
        await store.stop()
    }
}
