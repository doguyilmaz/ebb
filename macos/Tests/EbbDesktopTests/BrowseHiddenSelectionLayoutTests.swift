import AppKit
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class BrowseHiddenSelectionLayoutTests: XCTestCase {
    func testPathsAndUncheckFitAndRetainThePopoverHeightAfterClearing() throws {
        let paths = ["/scan/Archive/Report.pdf", "/scan/Current/Report.pdf"]
        let longPath = "/scan/Archive/" + String(repeating: "International Paperwork ", count: 12) + "Report.pdf"
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            let input = WindowKeyboardInput.State()
            let view = BrowseHiddenSelectionPopover(paths: Set(paths + [longPath]), countAtOpen: 3,
                                                   input: input, uncheck: { _ in }, close: {})
            let (host, window) = AppLibraryFixture.mount(view, size: CGSize(width: 472, height: 245),
                                                        appearance: NSAppearance(named: appearance))
            defer { window.contentView = nil }
            let labels = ["Checked outside this list", "Done", "Uncheck", "/scan/Archive/Report.pdf", "/scan/Current/Report.pdf"]
            let populated = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels { XCTAssertTrue(host.bounds.contains(try XCTUnwrap(populated[label], label))) }
            XCTAssertLessThan(try XCTUnwrap(populated["/scan/Current/Report.pdf"]).maxX, try XCTUnwrap(populated["Uncheck"]).minX)

            host.rootView = AnyView(BrowseHiddenSelectionPopover(paths: [], countAtOpen: 3, input: input, uncheck: { _ in }, close: {}))
            host.layoutSubtreeIfNeeded()
            let empty = try RenderedViewText.frames(in: host, labels: ["Checked outside this list", "No checked items outside this list.", "Done"])
            XCTAssertNotNil(empty["No checked items outside this list."])
            XCTAssertEqual(try XCTUnwrap(populated["Done"]).midY, try XCTUnwrap(empty["Done"]).midY, accuracy: 2.5)
            XCTAssertEqual(host.fittingSize.height, 245, accuracy: 1)
        }
    }
}
