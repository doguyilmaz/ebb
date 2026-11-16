import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class ServiceLoadingLayoutTests: XCTestCase {
    func testFirstServiceReadReservesTheCardBeforeItsResponse() async throws {
        try await checkFirstRead("running")
    }

    func testFailedFirstReadKeepsTheSameCardAndOffersRetry() async throws {
        try await checkFirstRead("failed")
    }

    func testUnsupportedServiceDoesNotRemoveTheReservedCard() async throws {
        try await checkFirstRead("unsupported")
    }

    private func checkFirstRead(_ variant: String) async throws {
        let gate = ReviewResponseGate(endpoint: "status")
        let response = expectation(description: "Service status returned")
        let base = ServiceReviewFixture.service("running")
        let service = ServiceSettingsService(status: {
            await gate.pause("status")
            response.fulfill()
            if variant == "failed" { throw EbbClientError.http(status: 503, message: "Fixture status could not be read", code: nil) }
            if variant == "unsupported" { return DaemonState(supported: false, installed: false, running: false) }
            return ServiceReviewFixture.daemon("running")
        }, latest: { nil }, read: base.read, pid: base.pid, review: base.review, start: base.start, wait: base.wait, now: base.now)
        let store = EbbStore()
        let host = NSHostingView(rootView: ServiceSettingsView(store: store, serviceOnly: true, service: service)
            .frame(width: 612).font(EbbTheme.body()).buttonStyle(EbbButtonStyle()).background(EbbTheme.paper))
        host.frame = CGRect(x: 0, y: 0, width: 612, height: 420)
        let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        defer { window.contentView = nil }
        await gate.waitUntilHeld()
        host.layoutSubtreeIfNeeded()
        let before = host.fittingSize
        await gate.release()
        await fulfillment(of: [response], timeout: 2)
        host.layoutSubtreeIfNeeded()
        let after = host.fittingSize
        XCTAssertGreaterThan(before.height, 200, "The service pane must not start as empty space")
        XCTAssertEqual(after.height, before.height, accuracy: 1, "The first service response must not insert an entire card")
        let expected = variant == "running" ? ["Running since"] : variant == "failed" ? ["Try again", "Details", "service status"] : ["unavailable on this Mac"]
        let text = try RenderedViewText.frames(in: host, labels: expected)
        for label in expected { XCTAssertNotNil(text[label], label) }
        await store.stop()
    }
}
