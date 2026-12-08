import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class ConnectionReadFailureLayoutTests: XCTestCase {
    func testLateConnectionFailureDoesNotAppendContentBelowTheService() async throws {
        let token = "ebb.connection-read.\(UUID())"
        await ReviewFixtureTransport.shared.register(token, reviews: [])
        await ReviewFixtureTransport.shared.respondWith(token, path: "/web", status: 503, data: Data(#"{"error":"Owned fixture access read failed","code":"fixture"}"#.utf8))
        await ReviewFixtureTransport.shared.respondWith(token, path: "/storage/disks", data: Data("[]".utf8))
        let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "web")
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let store = EbbStore()
        store.connection = .ready(try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: token, session: session))
        let (host, window) = AppLibraryFixture.mount(ServiceSettingsView(store: store, service: ServiceReviewFixture.service("running"))
            .buttonStyle(EbbButtonStyle()).foregroundStyle(EbbTheme.ink).background(EbbTheme.paper), size: CGSize(width: 1064, height: 496))
        defer { window.contentView = nil }
        await gate.waitUntilHeld()
        host.layoutSubtreeIfNeeded()
        let size = host.fittingSize
        let labels = ["Ignored findings", "Available disks"]
        let viewports = AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }.map { $0.convert($0.bounds, to: host) }
        let before = Result { try RenderedViewText.frames(in: host, labels: labels, exact: true) }
        await gate.release()
        let initial = try before.get()
        var after: [String: CGRect] = [:]
        let deadline = Date().addingTimeInterval(5)
        repeat {
            await Task.yield()
            host.layoutSubtreeIfNeeded()
            after = try RenderedViewText.frames(in: host, labels: labels + ["Retry", "Details", "0 connected"], exact: true)
        } while (after["Retry"] == nil || after["0 connected"] == nil) && Date() < deadline
        XCTAssertNotNil(after["Retry"], "A failed connection read must expose retry")
        XCTAssertNotNil(after["Details"], "The full error must remain available")
        XCTAssertNotNil(after["0 connected"], "The independent disk read must finish")
        XCTAssertEqual(host.fittingSize, size)
        XCTAssertEqual(AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }.map { $0.convert($0.bounds, to: host) }, viewports, "Web access and disks must retain their actual native viewports")
        for label in labels {
            XCTAssertEqual(try XCTUnwrap(after[label]).minY, try XCTUnwrap(initial[label]).minY, accuracy: 2, label)
        }
        let writes = await ReviewFixtureTransport.shared.writes(token)
        XCTAssertTrue(writes.isEmpty, "Inspection must not mutate service, access or findings")
        await store.stop()
        await ReviewFixtureTransport.shared.unregister(token)
    }
}
