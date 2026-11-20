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

    func testLowSpaceEditorStaysInItsSlotFromFirstMountThroughNativeEditing() throws {
        for width in [720.0, 1112.0] {
            for scheme in [ColorScheme.light, .dark] {
                let store = EbbStore()
                let state = store.preferencesState
                let settings = Settings(root: "", threads: 0, staleDays: 90, largeFile: "1GB", protect: [],
                    backgroundScans: true, lowSpaceGb: 20)
                store.settings = settings
                state.accept(settings)
                let view = PreferencesView(store: store, service: ServiceReviewFixture.service("running"))
                    .environment(\.colorScheme, scheme)
                let appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
                let (host, window) = AppLibraryFixture.mount(view, size: CGSize(width: width, height: 740))
                defer { window.contentView = nil }
                let field = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSTextField }
                    .first { $0.placeholderString == "20" })
                let surface = try XCTUnwrap(field.superview as? PreferenceTextField.Host)
                let initial = field.convert(field.bounds, to: host)
                XCTAssertEqual(surface.bounds.size, CGSize(width: 92, height: 34), "\(width), \(scheme)")
                XCTAssertEqual(initial.width, 84, "\(width), \(scheme)")
                XCTAssertEqual(field.frame.midY, surface.bounds.midY)
                XCTAssertTrue(surface.outlineBounds.contains(field.frame))
                XCTAssertEqual(field.font?.pointSize, 22)
                window.appearance = appearance
                host.layoutSubtreeIfNeeded()
                XCTAssertEqual(field.convert(field.bounds, to: host), initial)
                XCTAssertEqual(field.accessibilityLabel(), "Low-space reminder in GB")
                XCTAssertTrue(window.makeFirstResponder(field))
                let editor = try XCTUnwrap(field.currentEditor() as? NSTextView)
                for text in ["", "-1", "100001", "100000", "٣٥", "0"] {
                    editor.insertText(text, replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
                    host.layoutSubtreeIfNeeded()
                    XCTAssertEqual(state.lowSpace, text)
                    XCTAssertEqual(field.convert(field.bounds, to: host), initial, "\(width), \(scheme), \(text)")
                    XCTAssertTrue(field.currentEditor() === editor)
                    XCTAssertEqual(field.accessibilityHelp(), state.lowSpaceIssue ?? "Enter a whole number from 0 to 100000. Zero turns reminders off.")
                    switch text {
                    case "100000": XCTAssertEqual(state.draft?.lowSpaceGb, 100000)
                    case "٣٥": XCTAssertEqual(state.draft?.lowSpaceGb, 35)
                    case "0": XCTAssertEqual(state.draft?.lowSpaceGb, 0)
                    default: XCTAssertNil(state.draft)
                    }
                }
                state.discardChanges()
                host.layoutSubtreeIfNeeded()
                XCTAssertEqual(editor.string, "20")
                XCTAssertEqual(field.convert(field.bounds, to: host), initial)
                state.saving = true
                host.layoutSubtreeIfNeeded()
                XCTAssertFalse(field.isEnabled)
                XCTAssertEqual(field.convert(field.bounds, to: host), initial)
                state.saving = false
                host.layoutSubtreeIfNeeded()
                XCTAssertTrue(field.isEnabled)
                XCTAssertEqual(field.convert(field.bounds, to: host), initial)
            }
        }
    }

    func testSettingsInputKeepsDarkCornersQuietAndPaintsKeyboardFocusInPlace() throws {
        for style in [PreferenceTextField.Style.compact, .largeNumber] {
            let surface = PreferenceTextField.Host(style: style)
            let window = FocusWindow(contentRect: surface.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: .darkAqua)
            window.contentView = surface
            defer { window.contentView = nil }
            surface.layoutSubtreeIfNeeded()
            let initialFrame = surface.field.frame
            let initial = try edge(of: surface, inspectCorners: true)
            XCTAssertTrue(window.makeFirstResponder(surface.field))
            XCTAssertNotNil(surface.field.currentEditor())
            let focused = try edge(of: surface)
            XCTAssertGreaterThan(focused.greenComponent - initial.greenComponent, 0.4)
            XCTAssertEqual(surface.field.frame, initialFrame)
            XCTAssertTrue(window.makeFirstResponder(nil))
            XCTAssertNil(surface.field.currentEditor())
            let blurred = try edge(of: surface)
            XCTAssertEqual(blurred.blueComponent, initial.blueComponent, accuracy: 0.01)
            XCTAssertEqual(surface.field.frame, initialFrame)
        }
    }

    private func edge(of surface: PreferenceTextField.Host, inspectCorners: Bool = false) throws -> NSColor {
        let bitmap = try XCTUnwrap(surface.bitmapImageRepForCachingDisplay(in: surface.bounds))
        surface.cacheDisplay(in: surface.bounds, to: bitmap)
        let scale = CGFloat(bitmap.pixelsHigh) / surface.bounds.height
        let top = Int((surface.bounds.height - surface.outlineBounds.maxY) * scale)
        if inspectCorners {
            let corner = Int(9 * scale)
            for y in top..<(top + corner) {
                for x in 0..<corner {
                    for sampleX in [x, bitmap.pixelsWide - 1 - x] {
                        let sample = try XCTUnwrap(bitmap.colorAt(x: sampleX, y: y)?.usingColorSpace(.deviceRGB))
                        XCTAssertLessThan(sample.redComponent, 0.45, "Unfocused dark input corner at \(sampleX), \(y)")
                    }
                }
            }
        }
        return try XCTUnwrap(bitmap.colorAt(x: bitmap.pixelsWide / 2, y: top)?.usingColorSpace(.deviceRGB))
    }

    private final class FocusWindow: NSWindow {
        override var isKeyWindow: Bool { true }
    }
}
