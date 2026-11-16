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
            for root in ["/", "/SampleDisk/Creative projects/İstanbul 東京", ""] {
                state.root = root
                host.layoutSubtreeIfNeeded()
                XCTAssertEqual(field.convert(field.bounds, to: host), initial, "The first typed character must not shrink the editor or move its chooser")
                XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === field })
            }
        }
    }
}
