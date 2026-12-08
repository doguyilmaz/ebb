import AppKit
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class PreferencePatternEditorTests: XCTestCase {
    func testNativePatternEditingPreservesLiteralInputAndUsesAnAutoHidingOverlayScroller() throws {
        let state = PreferencesState()
        let binding = Binding(get: { state.protect }, set: { state.protect = $0 })
        let (host, window) = AppLibraryFixture.mount(PreferencePatternEditor(text: binding), size: CGSize(width: 600, height: 230))
        defer { window.contentView = nil }
        let scroll = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }.first)
        let editor = try XCTUnwrap(scroll.documentView as? NSTextView)
        XCTAssertTrue(scroll.autohidesScrollers)
        XCTAssertEqual(scroll.scrollerStyle, .overlay)
        XCTAssertEqual(scroll.verticalScroller?.controlSize, .small)
        XCTAssertTrue(try XCTUnwrap(scroll.verticalScroller).isHidden, "An empty editor must not show a full-height disabled scroller")
        XCTAssertFalse(editor.isAutomaticQuoteSubstitutionEnabled)
        XCTAssertFalse(editor.isAutomaticDashSubstitutionEnabled)
        XCTAssertFalse(editor.isAutomaticTextReplacementEnabled)
        let pattern = "~/Müşteri arşivi/東京/**\n/owned/a--b/[0-9]*\n/owned/\"quotes\"/**"
        window.makeFirstResponder(editor)
        editor.insertText(pattern, replacementRange: NSRange(location: 0, length: 0))
        host.layoutSubtreeIfNeeded()
        XCTAssertEqual(state.protect, pattern)
        XCTAssertEqual(editor.string, pattern)
        editor.setSelectedRange(NSRange(location: 3, length: 4))
        host.layoutSubtreeIfNeeded()
        XCTAssertEqual(editor.selectedRange(), NSRange(location: 3, length: 4))
        editor.insertText(String(repeating: "\n/owned/long-pattern/**", count: 60), replacementRange: NSRange(location: (editor.string as NSString).length, length: 0))
        host.layoutSubtreeIfNeeded()
        XCTAssertGreaterThan(editor.bounds.height, scroll.contentSize.height)
        XCTAssertGreaterThan(try XCTUnwrap(scroll.verticalScroller).knobProportion, 0)
        XCTAssertLessThan(try XCTUnwrap(scroll.verticalScroller).knobProportion, 1)
        XCTAssertEqual(state.protect, editor.string)
    }

    func testDisabledOrDetachedEditorCannotMutateDraftAndDetachReleasesBinding() {
        var owner: PreferencesState? = PreferencesState()
        weak var released = owner
        let coordinator = PreferencePatternEditorCoordinator(text: Binding(get: { [state = owner!] in state.protect }, set: { [state = owner!] in state.protect = $0 }))
        let editor = NSTextView(); coordinator.editor = editor
        editor.string = "/owned/**"; editor.isEditable = false
        coordinator.textDidChange(Notification(name: NSText.didChangeNotification, object: editor))
        XCTAssertEqual(owner?.protect, "")
        editor.isEditable = true
        coordinator.textDidChange(Notification(name: NSText.didChangeNotification, object: editor))
        XCTAssertEqual(owner?.protect, "/owned/**")
        owner = nil; XCTAssertNotNil(released)
        coordinator.detach(); XCTAssertNil(released)
        editor.string = "/owned/retired/**"
        coordinator.textDidChange(Notification(name: NSText.didChangeNotification, object: editor))
        XCTAssertEqual(coordinator.text.wrappedValue, "")
    }
}
