import AppKit
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class BrowseSelectionReviewTests: XCTestCase {
    func testTheSelectionIsNamedBesideTheReviewButtonOnlyWhenThereIsOne() throws {
        let store = EbbStore()
        let view = BrowseSelectionReview(store: store, needsLocation: false)
            .frame(width: 360, height: 44, alignment: .trailing).padding(20).background(EbbTheme.panel)
        let (host, window) = AppLibraryFixture.mount(view, size: CGSize(width: 400, height: 84), appearance: NSAppearance(named: .aqua))
        defer { window.contentView = nil }
        let labels = ["Nothing selected", "Remove selected"]
        let empty = try RenderedViewText.frames(in: host, labels: labels, retryMissing: true)
        XCTAssertNil(empty[labels[0]])
        let alone = try XCTUnwrap(empty[labels[1]], labels[1])
        XCTAssertEqual(alone.midY, host.bounds.midY, accuracy: 3)

        store.selectedPaths = ["/Owned/file"]
        host.layoutSubtreeIfNeeded()
        let selected = try RenderedViewText.frames(in: host, labels: ["1 item selected", labels[1]], retryMissing: true)
        let caption = try XCTUnwrap(selected["1 item selected"])
        let button = try XCTUnwrap(selected[labels[1]])
        XCTAssertEqual(caption.midY, button.midY, accuracy: 3)
        XCTAssertLessThan(caption.maxX, button.minX)
        XCTAssertEqual(button.midX, alone.midX, accuracy: 3)
    }
}
