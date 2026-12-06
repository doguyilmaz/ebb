import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class BrowseHiddenSelectionLayoutTests: XCTestCase {
    func testHiddenChecksFollowTheVisibleInventoryAndTheCurrentDraft() {
        func file(_ name: String) -> FileItem {
            FileItem(path: "/scan/" + name, name: name, kind: "file", alloc: 1, bytes: 1, files: 1, modified: 1)
        }
        let visibility = BrowseSelectionVisibility()
        let a = file("A"), b = file("B"), c = file("C")
        var items = [a, b]
        let checked: FilePathSet = [a.path, c.path]
        XCTAssertEqual(visibility.hidden(checked, among: items), [c.path])
        XCTAssertEqual(visibility.hidden([b.path], among: items), [])
        items[0] = c
        XCTAssertEqual(visibility.hidden(checked, among: items), [a.path])
        XCTAssertEqual(visibility.hidden(checked, among: []), checked)
        XCTAssertEqual(visibility.hidden([], among: items), [])
        XCTAssertEqual(visibility.hidden(checked, among: [a]), [c.path])
    }

    func testPathsAndUncheckFitAndRetainThePopoverHeightAfterClearing() throws {
        let paths = ["/scan/Archive/Report.pdf", "/scan/Current/Report.pdf"]
        let longPath = "/scan/Archive/" + String(repeating: "International Paperwork ", count: 12) + "Report.pdf"
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            let input = WindowKeyboardInput.State()
            let view = BrowseHiddenSelectionPopover(paths: FilePathSet(paths + [longPath]), countAtOpen: 3,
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
