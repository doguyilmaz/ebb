import AppKit
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class PermanentActionButtonTests: XCTestCase {
    func testHoldOnlyConfirmsOnReleaseAndCannotResumeAfterCancellation() async throws {
        let button = HoldControl(frame: NSRect(x: 0, y: 0, width: 200, height: 30))
        var count = 0
        button.confirm = { count += 1 }
        button.begin(at: 0)
        button.finish(at: 0.9, inside: true)
        XCTAssertEqual(count, 0)
        button.begin(at: 1)
        button.cancelHold()
        button.finish(at: 3, inside: true)
        XCTAssertEqual(count, 0)
        button.begin(at: 4)
        try await Task.sleep(nanoseconds: 1_150_000_000)
        XCTAssertEqual(button.phase, .ready)
        XCTAssertEqual(count, 0)
        button.finish(at: 5.1, inside: true)
        button.finish(at: 6, inside: true)
        XCTAssertEqual(count, 1)
        button.isEnabled = false
        button.begin(at: 7)
        XCTAssertEqual(button.phase, .idle)
    }

    func testKeyboardActionHasASeparateEnabledGate() {
        let button = HoldControl(frame: .zero)
        var count = 0
        button.confirm = { count += 1 }
        button.isEnabled = false
        button.performClick(nil)
        XCTAssertEqual(count, 0)
        button.isEnabled = true
        button.performClick(nil)
        XCTAssertEqual(count, 1)
    }

    func testMountedButtonCoversLabelAndCancelsOutside() async throws {
        var calls = 0
        let (host, window) = AppLibraryFixture.mount(
            PermanentActionButton(title: "Delete Permanently", enabled: true) { calls += 1 },
            size: CGSize(width: 330, height: 50))
        defer { window.contentView = nil }
        let button = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? HoldControl }.first)
        XCTAssertGreaterThan(button.frame.width, 140)
        XCTAssertEqual(button.frame.height, 24, accuracy: 1)
        button.begin(at: 1)
        try await Task.sleep(nanoseconds: 480_000_000)
        try renderFixture(host, name: "hold-progress")
        try await Task.sleep(nanoseconds: 680_000_000)
        XCTAssertEqual(button.phase, .ready)
        try renderFixture(host, name: "hold-ready")
        button.finish(at: 3, inside: false)
        XCTAssertEqual(button.phase, .idle)
        XCTAssertEqual(calls, 0)
    }
}
