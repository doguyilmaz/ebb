import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class AppConfigurationReferencesTests: XCTestCase {
    private let appPath = "/OwnedFixture/Applications/Harbor Studio.app"
    private let operationID = "70e000000715-0"

    private func completedRemoval(role: String = "application") -> EbbCore.Operation {
        .init(id: operationID, planId: "70e000000715", path: appPath, action: "trash", time: "2026-11-27T10:00:00Z",
              result: "done", trashUrl: "/OwnedFixture/.Trash/Harbor Studio.app", trashIdentity: "owned-fixture",
              appContext: .init(name: "Harbor Studio", role: role))
    }

    func testOnlyCompletedAppBundleReceiptsOfferTheNativeAction() throws {
        let complete = OperationReceipt(operation: completedRemoval(), restored: false)
        XCTAssertTrue(complete.canCheckConfiguration)
        XCTAssertFalse(OperationReceipt(operation: completedRemoval(role: "data"), restored: false).canCheckConfiguration)
        XCTAssertFalse(OperationReceipt(operation: completedRemoval(), restored: true).canCheckConfiguration)

        let label = "Check configuration references"
        for supportsCheck in [false, true] {
            let store = EbbStore()
            if supportsCheck { store.engineCapabilities.insert("app-configuration-references-v1") }
            store.connection = .ready(try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: "fixture"))
            let (host, window) = AppLibraryFixture.mount(OperationReceiptInspector(store: store, receipt: complete),
                size: CGSize(width: 515, height: 690))
            defer { window.contentView = nil }
            let frames = try RenderedViewText.frames(in: host, labels: [label, "Put back"])
            if supportsCheck {
                let button = try XCTUnwrap(frames[label])
                XCTAssertLessThan(button.maxY, try XCTUnwrap(frames["Put back"]).minY)
            } else {
                XCTAssertNil(frames[label])
            }
        }
    }

    func testExactLocationReportAndConnectionOwnershipInBothAppearances() async throws {
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            let token = "ebb.configuration-references.\(UUID())"
            await ReviewFixtureTransport.shared.register(token, reviews: [])
            let config = URLSessionConfiguration.ephemeral
            config.protocolClasses = [ReviewURLProtocol.self]
            let session = URLSession(configuration: config)
            defer { session.invalidateAndCancel() }
            let route = "/ops/\(operationID)/configuration-references"
            let result = Data(#"{"operationId":"70e000000715-0","originalPath":"/OwnedFixture/Applications/Harbor Studio.app","filesChecked":2,"filesSkipped":1,"limited":false,"locations":[{"path":"/OwnedFixture/.zshrc","line":4},{"path":"/OwnedFixture/.config/fish/config.fish","line":18}]}"#.utf8)
            await ReviewFixtureTransport.shared.respondWith(token, path: route, data: result)
            let store = EbbStore()
            let client = try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: token, session: session)
            store.connection = .ready(client)
            let (host, window) = AppLibraryFixture.mount(
                AppConfigurationReferencesView(store: store, owner: client, operation: completedRemoval(), close: {})
                    .environment(\.colorScheme, appearance == .darkAqua ? .dark : .light),
                size: CGSize(width: 650, height: 450), appearance: NSAppearance(named: appearance)
            )
            defer { window.contentView = nil }
            let labels = ["Configuration references", ".zshrc", "Line 4", "Line 18", "2 checked", "1 unavailable", "Done"]
            var frames: [String: CGRect] = [:]
            for _ in 0..<12 {
                await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
                host.layoutSubtreeIfNeeded()
                frames = try RenderedViewText.frames(in: host, labels: labels)
                if frames["Line 18"] != nil { break }
            }
            for label in labels { XCTAssertNotNil(frames[label], label) }
            let done = try XCTUnwrap(frames["Done"])
            XCTAssertLessThan(try XCTUnwrap(frames["Line 18"]).maxY, done.minY)
            let requests = await ReviewFixtureTransport.shared.requests(token)
            XCTAssertEqual(requests.map(\.path), ["/api/v1" + route])
            XCTAssertEqual(requests.first?.method, "GET")
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let name = "app-configuration-references-\(appearance == .darkAqua ? "dark" : "light").png"
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                    .write(to: URL(fileURLWithPath: directory).appendingPathComponent(name))
            }
            store.connection = .failed("Fixture replacement")
            host.layoutSubtreeIfNeeded()
            let replaced = try RenderedViewText.frames(in: host, labels: ["connection changed", "Line 18", "Done"])
            XCTAssertNotNil(replaced["connection changed"])
            XCTAssertNil(replaced["Line 18"])
            XCTAssertEqual(try XCTUnwrap(replaced["Done"]).midY, done.midY, accuracy: 1)
            await ReviewFixtureTransport.shared.unregister(token)
            await store.stop()
        }
    }
}
