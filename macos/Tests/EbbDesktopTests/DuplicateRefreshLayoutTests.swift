import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class DuplicateRefreshLayoutTests: XCTestCase {
    func testRefreshPreservesExpandedComparisonAndKeepsBothCaptionsInsideThePane() async throws {
        for width in [1112.0, 1292.0] {
            for dark in [false, true] {
                let store = try OverviewFixture.store()
                store.section = .duplicates
                store.duplicateChoices.comparisonExpanded = true
                store.duplicates = DuplicatesState(result: result("before"))
                let (host, window) = AppLibraryFixture.mount(DuplicatesView(store: store)
                    .buttonStyle(EbbButtonStyle()).environment(\.colorScheme, dark ? .dark : .light),
                    size: CGSize(width: width, height: 704))
                defer { window.contentView = nil }
                window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                host.layoutSubtreeIfNeeded()
                let original = try captions(in: host)
                let originalRight = try RenderedHeadingPixels.trailingEdges(in: host, headings: original)
                let originalTop = try RenderedHeadingPixels.topEdges(in: host, headings: original)
                for state in [DuplicatesState(running: true, result: result("before")),
                              DuplicatesState(result: result("after"))] {
                    store.duplicates = state
                    host.layoutSubtreeIfNeeded()
                    XCTAssertTrue(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateOutlineView }.isEmpty,
                                  "Refreshing must not collapse an enlarged comparison back to the copies table")
                    let current = try captions(in: host)
                    let currentRight = try RenderedHeadingPixels.trailingEdges(in: host, headings: current)
                    let currentTop = try RenderedHeadingPixels.topEdges(in: host, headings: current)
                    for (index, after) in current.enumerated() {
                        XCTAssertEqual(currentRight[index], originalRight[index], accuracy: 1, "width=\(width) dark=\(dark) caption=\(index) OCR before=\(original[index]) after=\(after)")
                        XCTAssertEqual(currentTop[index], originalTop[index], accuracy: 1)
                        XCTAssertTrue(host.bounds.insetBy(dx: 20, dy: 20).contains(after))
                    }
                }
                store.duplicateChoices.comparisonExpanded = false
                host.layoutSubtreeIfNeeded()
                XCTAssertFalse(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateOutlineView }.isEmpty,
                               "The user can still return to the copies table")
                await store.stop()
            }
        }
    }

    func testRefreshErrorDoesNotMoveExistingComparison() async throws {
        let store = try OverviewFixture.store()
        store.duplicates = DuplicatesState(result: result("before"))
        let (host, window) = AppLibraryFixture.mount(DuplicatesView(store: store).buttonStyle(EbbButtonStyle()),
                                                  size: CGSize(width: 1112, height: 704))
        defer { window.contentView = nil }
        let original = try captions(in: host)
        let originalTop = try RenderedHeadingPixels.topEdges(in: host, headings: original)
        store.duplicates = DuplicatesState(result: result("before"), error: "Could not finish the search. The selected folder is no longer available. Reconnect the disk and try again.")
        host.layoutSubtreeIfNeeded()
        let current = try captions(in: host)
        let currentTop = try RenderedHeadingPixels.topEdges(in: host, headings: current)
        for (before, after) in zip(originalTop, currentTop) {
            XCTAssertEqual(after, before, accuracy: 1, "Error feedback must use the existing status area")
        }
        let feedback = try RenderedViewText.frames(in: host, labels: ["Search needs attention", "Details"])
        XCTAssertNotNil(feedback["Search needs attention"])
        XCTAssertNotNil(feedback["Details"])
        await store.stop()
    }

    private func captions(in host: NSView) throws -> [CGRect] {
        let labels = ["Kept copy", "Compare with"]
        let frames = try RenderedViewText.frames(in: host, labels: labels)
        return try labels.map { try XCTUnwrap(frames[$0], $0) }
    }

    private func result(_ time: String) -> DuplicateResult {
        .init(root: "/SampleDisk", time: time,
              groups: [.init(size: 4_000_000, copies: [
                .init(path: "/SampleDisk/Originals/Travel photograph — İstanbul 東京.png", bytes: 4_000_000),
                .init(path: "/SampleDisk/Archive/Travel photograph — İstanbul 東京.png", bytes: 4_000_000)])],
              minSize: 10_000_000, verification: "stable-files-v1")
    }
}
