import AppKit
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class PreferencesLocationLayoutTests: XCTestCase {
    func testTypingAndClearingTheScanRootDoesNotResizeTheActiveField() throws {
        for width in [720.0, 1112.0] {
            let state = PreferencesState()
            let (host, window) = AppLibraryFixture.mount(PreferencesScanPane(state: state, chooseFolder: {})
                .buttonStyle(.bordered).controlSize(.large), size: CGSize(width: width, height: 560))
            defer { window.contentView = nil }
            let field = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSTextField }.first { $0.placeholderString == "This Mac" })
            let initial = field.convert(field.bounds, to: host)
            XCTAssertEqual(field.accessibilityLabel(), "Default scan location")
            XCTAssertGreaterThan(initial.width, width / 2)
            XCTAssertTrue(window.makeFirstResponder(field))
            let editor = try XCTUnwrap(field.currentEditor() as? NSTextView)
            let label = "Choose folder"
            let chooser = try XCTUnwrap(RenderedViewText.frames(in: host, labels: [label])[label])
            let chooserLeft = try RenderedHeadingPixels.leadingEdges(in: host, headings: [chooser])[0]
            let chooserTop = try RenderedHeadingPixels.topEdges(in: host, headings: [chooser])[0]
            for root in ["/", "/SampleDisk/Creative projects/İstanbul 東京", ""] {
                editor.insertText(root, replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
                host.layoutSubtreeIfNeeded()
                XCTAssertEqual(state.root, root)
                XCTAssertEqual(field.convert(field.bounds, to: host), initial, "The first typed character must not shrink the editor or move its chooser")
                XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === field })
                let currentChooser = try XCTUnwrap(RenderedViewText.frames(in: host, labels: [label])[label])
                XCTAssertEqual(try RenderedHeadingPixels.leadingEdges(in: host, headings: [currentChooser])[0], chooserLeft, accuracy: 1)
                XCTAssertEqual(try RenderedHeadingPixels.topEdges(in: host, headings: [currentChooser])[0], chooserTop, accuracy: 1)
            }
            state.root = "/SampleDisk/Folder picker result"
            host.layoutSubtreeIfNeeded()
            XCTAssertEqual(editor.string, state.root)
            XCTAssertEqual(field.convert(field.bounds, to: host), initial)
        }
    }
}
