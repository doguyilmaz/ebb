import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class DuplicateRefreshLayoutTests: XCTestCase {
    override class func setUp() {
        super.setUp()
        UserDefaults.standard.register(defaults: ["duplicates.comparison": true])
    }

    func testRefreshPreservesExpandedComparisonAndKeepsBothCaptionsInsideThePane() async throws {
        for width in [1112.0, 1292.0] {
            for dark in [false, true] {
                let store = try OverviewFixture.store()
                store.section = .duplicates
                store.duplicateChoices.comparisonExpanded = true
                store.duplicates = DuplicatesState(result: result("before"))
                let (host, window) = AppLibraryFixture.mount(DuplicatesView(store: store)
                    .buttonStyle(EbbButtonStyle()).background(EbbTheme.paper),
                    size: CGSize(width: width, height: 704), appearance: NSAppearance(named: dark ? .darkAqua : .aqua))
                defer { window.contentView = nil }
                host.layoutSubtreeIfNeeded()
                if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                    host.cacheDisplay(in: host.bounds, to: bitmap)
                    let data = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                    let name = "comparison-\(Int(width))-\(dark ? "dark" : "light").png"
                    try data.write(to: URL(fileURLWithPath: directory).appendingPathComponent(name))
                }
                let original = try captions(in: host)
                let originalRight = try RenderedHeadingPixels.trailingEdges(in: host, headings: original)
                let originalTop = try RenderedHeadingPixels.topEdges(in: host, headings: original)
                let viewport = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateOutlineScrollView }.first)
                let viewportFrame = viewport.convert(viewport.bounds, to: host)
                for state in [DuplicatesState(running: true, result: result("before")),
                              DuplicatesState(result: result("after"))] {
                    store.duplicates = state
                    host.layoutSubtreeIfNeeded()
                    let views = AppLibraryFixture.views(host)
                    XCTAssertTrue(store.duplicateChoices.comparisonExpanded)
                    XCTAssertFalse(views.contains { $0 is DuplicateMatchScrollView }, "The matches rail remains hidden")
                    XCTAssertTrue(views.contains { $0 === viewport })
                    XCTAssertEqual(viewport.convert(viewport.bounds, to: host), viewportFrame)
                    let current = try captions(in: host)
                    let currentRight = try RenderedHeadingPixels.trailingEdges(in: host, headings: original)
                    let currentTop = try RenderedHeadingPixels.topEdges(in: host, headings: original)
                    for (index, after) in current.enumerated() {
                        XCTAssertEqual(currentRight[index], originalRight[index], accuracy: 1, "width=\(width) dark=\(dark) caption=\(index) OCR before=\(original[index]) after=\(after)")
                        XCTAssertEqual(currentTop[index], originalTop[index], accuracy: 1)
                        XCTAssertTrue(host.bounds.insetBy(dx: 20, dy: 20).contains(after))
                    }
                }
                store.duplicateChoices.comparisonExpanded = false
                host.layoutSubtreeIfNeeded()
                XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 is DuplicateMatchScrollView },
                              "Restoring the comparison restores the matches rail")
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
        let frames = try RenderedViewText.frames(in: host, labels: labels, retryMissing: true)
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
