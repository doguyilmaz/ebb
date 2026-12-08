import AppKit
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class BrowseSelectionReviewTests: XCTestCase {
    func testAnEmptySelectionIsNamedAboveTheReviewButton() throws {
        let store = EbbStore()
        let view = BrowseSelectionReview(store: store, needsLocation: false)
            .frame(width: 224, height: 44, alignment: .trailing).padding(20).background(EbbTheme.panel)
        let (host, window) = AppLibraryFixture.mount(view, size: CGSize(width: 264, height: 84), appearance: NSAppearance(named: .aqua))
        defer { window.contentView = nil }
        let labels = ["Nothing selected", "Remove selection"]
        let frames = try RenderedViewText.frames(in: host, labels: labels, retryMissing: true)
        let caption = try XCTUnwrap(frames[labels[0]], labels[0])
        let button = try XCTUnwrap(frames[labels[1]], labels[1])
        XCTAssertGreaterThan(abs(caption.midY - button.midY), 12)
        XCTAssertEqual(caption.maxX, button.maxX, accuracy: 24)

        store.selectedPaths = ["/Owned/file"]
        host.layoutSubtreeIfNeeded()
        let selected = try RenderedViewText.frames(in: host, labels: ["1 from Browse"], retryMissing: true)
        XCTAssertNotNil(selected["1 from Browse"])
    }
}
