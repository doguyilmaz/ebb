import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class PreferencesNumericEditingTests: XCTestCase {
    func testInvalidVisibleNumericTextRemainsAnUnsavedDraft() throws {
        let state = PreferencesState()
        state.accept(Settings(root: "", threads: 0, staleDays: 90, largeFile: "1GB", protect: [], backgroundScans: true, lowSpaceGb: 20))
        let (host, window) = AppLibraryFixture.mount(PreferencesScanPane(state: state, chooseFolder: {}), size: CGSize(width: 720, height: 560))
        defer { window.contentView = nil }
        let field = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSTextField }.first { $0.placeholderString == "90" })
        field.stringValue = "not a number"
        try XCTUnwrap(field.delegate).controlTextDidChange?(Notification(name: NSControl.textDidChangeNotification, object: field))
        host.layoutSubtreeIfNeeded()
        XCTAssertTrue(state.dirty, "Invalid text visible in an editable preference must remain a draft, not silently become the previous value")
        XCTAssertEqual(field.stringValue, "not a number")
    }

    func testNumericDraftsAcceptWholeDecimalDigitsAndRejectInvalidOrOutOfRangeValues() {
        let state = PreferencesState()
        let baseline = Settings(root: "", threads: 0, staleDays: 90, largeFile: "1GB", protect: ["~/Documents/**"], backgroundScans: true, lowSpaceGb: 20)
        state.accept(baseline)
        for text in ["", " ", "letters", "1.5", "-1", "0", "3651", String(repeating: "9", count: 80)] {
            state.staleDays = text
            XCTAssertNil(state.draft, text); XCTAssertNotNil(state.staleDaysIssue, text); XCTAssertTrue(state.dirty)
            state.accept(baseline)
            XCTAssertEqual(state.staleDays, text, "Refreshing settings cannot discard invalid visible input")
            XCTAssertEqual(state.protectionPatterns, baseline.protect)
        }
        for text in ["1", "3650", " 120 ", "١٢٠", "１２０"] {
            state.staleDays = text
            XCTAssertNotNil(state.draft, text); XCTAssertNil(state.staleDaysIssue, text)
        }
        state.staleDays = "90"
        for text in ["", "-1", "20.5", "100001", String(repeating: "9", count: 80)] {
            state.lowSpace = text
            XCTAssertNil(state.draft, text); XCTAssertEqual(state.firstInvalidPage, .general)
        }
        for text in ["0", "100000", "٢٠", " 20 "] {
            state.lowSpace = text
            XCTAssertNotNil(state.draft, text); XCTAssertNil(state.lowSpaceIssue, text)
        }
        state.staleDays = "invalid"; state.lowSpace = "invalid"
        XCTAssertEqual(state.firstInvalidPage, .general)
        state.lowSpace = "20"; XCTAssertEqual(state.firstInvalidPage, .scanning)
        state.addProtection("~/Projects/**")
        XCTAssertEqual(state.protectionPatterns, ["~/Documents/**", "~/Projects/**"])
        state.discardChanges()
        XCTAssertEqual(state.draft, baseline); XCTAssertFalse(state.dirty)
        XCTAssertNil(state.validationSummary)
    }

    func testLowSpaceTextBindingKeepsInvalidInputAndCorrectsWithoutReplacingTheField() throws {
        let state = PreferencesState()
        state.accept(Settings(root: "", threads: 0, staleDays: 90, largeFile: "1GB", protect: [], backgroundScans: true, lowSpaceGb: 20))
        let view = PreferencesGeneralPane(state: state, appearance: .constant("system"), showMenuBar: .constant(true), engineEditable: true, showConnections: {})
        let (host, window) = AppLibraryFixture.mount(view, size: CGSize(width: 720, height: 560))
        defer { window.contentView = nil }
        let field = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSTextField }.first { $0.placeholderString == "20" })
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        let initial = field.convert(field.bounds, to: host)
        for text in ["", "not a number", "100001", "35"] {
            field.stringValue = text
            try XCTUnwrap(field.delegate).controlTextDidChange?(Notification(name: NSControl.textDidChangeNotification, object: field))
            host.layoutSubtreeIfNeeded()
            XCTAssertEqual(state.lowSpace, text)
            XCTAssertEqual(field.stringValue, text)
            XCTAssertEqual(field.convert(field.bounds, to: host), initial)
            XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === field })
            if text != "35" { XCTAssertNil(state.draft) }
        }
        XCTAssertEqual(state.draft?.lowSpaceGb, 35); XCTAssertNil(state.lowSpaceIssue)
    }

}
