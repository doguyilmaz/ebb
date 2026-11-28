import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class PreferencesValidationLayoutTests: XCTestCase {
    func testInlineValidationPreservesFieldsAndFooterAtBothSizesAndAppearances() throws {
        for width in [720.0, 1112.0] {
            for (name, scheme) in [("light", ColorScheme.light), ("dark", .dark)] {
                for page in [PreferencesPage.general, .scanning] {
                    let store = EbbStore(), state = store.preferencesState
                    let settings = Settings(root: "", threads: 0, staleDays: 90, largeFile: "1GB", protect: [], backgroundScans: true, lowSpaceGb: 20)
                    store.settings = settings; state.accept(settings)
                    let (host, window) = AppLibraryFixture.mount(PreferencesView(store: store, initialPage: page, service: ServiceReviewFixture.service("running"))
                        .environment(\.colorScheme, scheme), size: CGSize(width: width, height: 740), appearance: NSAppearance(named: name == "light" ? .aqua : .darkAqua))
                    defer { window.contentView = nil }
                    let field = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSTextField }.first { $0.placeholderString == (page == .general ? "20" : "90") })
                    let footer = CGRect(x: 0, y: 652, width: width, height: 76)
                    let labels = ["Discard changes", "Save preferences"]
                    let initialActions = try RenderedViewText.frames(in: host, labels: labels, region: footer)
                    let beforeBoxes = try labels.map { try XCTUnwrap(initialActions[$0]) }
                    let beforeInk = try RenderedHeadingPixels.leadingEdges(in: host, headings: beforeBoxes, minimumContrast: 0.08)
                    let beforeTop = try RenderedHeadingPixels.topEdges(in: host, headings: beforeBoxes, minimumContrast: 0.08)
                    // Capture the displayed geometry after the window applies its appearance.
                    let initial = field.convert(field.bounds, to: host)
                    if page == .scanning {
                        XCTAssertEqual(field.controlSize, .regular, "The Scanning field has a 28-point slot")
                        XCTAssertLessThanOrEqual(initial.height, 28)
                        let surface = try XCTUnwrap(field.superview as? PreferenceTextField.Host)
                        let number = surface.convert(surface.outlineBounds, to: host)
                        let unit = try XCTUnwrap(RenderedViewText.frames(in: host, labels: ["days"])["days"])
                        XCTAssertGreaterThanOrEqual(unit.minX, number.maxX + 2, "The unit must clear the native input surface")
                        let largeFile = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSTextField }.first { $0.accessibilityLabel() == "Large file threshold" })
                        XCTAssertEqual(largeFile.controlSize, .regular)
                        XCTAssertLessThanOrEqual(largeFile.convert(largeFile.bounds, to: host).height, 28)
                    }
                    for text in ["", "not a number", "100001", "35"] {
                        if page == .general { state.lowSpace = text } else { state.staleDays = text }
                        host.layoutSubtreeIfNeeded()
                        XCTAssertEqual(field.convert(field.bounds, to: host), initial, "\(page), \(name), width \(width), value '\(text)'")
                        XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === field })
                        let actions = try RenderedViewText.frames(in: host, labels: labels, region: footer)
                        let afterBoxes = try labels.map { try XCTUnwrap(actions[$0]) }
                        let afterInk = try RenderedHeadingPixels.leadingEdges(in: host, headings: afterBoxes, minimumContrast: 0.08)
                        let afterTop = try RenderedHeadingPixels.topEdges(in: host, headings: afterBoxes, minimumContrast: 0.08)
                        for index in labels.indices {
                            XCTAssertEqual(beforeInk[index], afterInk[index], accuracy: 1)
                            XCTAssertEqual(beforeTop[index], afterTop[index], accuracy: 1, "\(labels[index]) moves through validation")
                        }
                        let scroll = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }.first)
                        XCTAssertLessThanOrEqual(try XCTUnwrap(scroll.documentView).bounds.height, scroll.contentSize.height + 1)
                        if text != "35" {
                            let hint = page == .general ? "whole numbers" : "whole days"
                            let textFrames = try RenderedViewText.frames(in: host, labels: [hint, "Check highlighted values"])
                            for label in [hint, "Check highlighted values"] { XCTAssertTrue(host.bounds.contains(try XCTUnwrap(textFrames[label], label))) }
                        }
                        if text == "not a number", let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
                            try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("preferences-validation-\(page)-\(Int(width))-\(name).png"))
                        }
                    }
                }
            }
        }
    }

    func testCompactFieldEditsTheDraftAndReflectsExternalValues() throws {
        let state = PreferencesState()
        state.staleDays = "90"
        let (host, window) = AppLibraryFixture.mount(PreferencesScanPane(state: state, chooseFolder: {}))
        defer { window.contentView = nil }
        let field = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSTextField }.first { $0.placeholderString == "90" })
        XCTAssertEqual(field.stringValue, "90")
        field.stringValue = "abc"
        let delegate = try XCTUnwrap(field.delegate)
        delegate.controlTextDidChange?(Notification(name: NSControl.textDidChangeNotification, object: field))
        XCTAssertEqual(state.staleDays, "abc")
        state.staleDays = "35"
        host.layoutSubtreeIfNeeded()
        XCTAssertEqual(field.stringValue, "35")
        XCTAssertEqual(field.accessibilityLabel(), "Old files after days")
        let surface = try XCTUnwrap(field.superview as? PreferenceTextField.Host)
        XCTAssertEqual(surface.outlineBounds.width, 58)
        XCTAssertEqual(surface.outlineBounds.height, 28)
        XCTAssertEqual(field.frame.midY, surface.outlineBounds.midY)
    }
}
