import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class OperationHistoryTransitionLayoutTests: XCTestCase {
    func testRefreshingKeepsFooterTextAndTheNativeTableInPlace() async throws {
        let token = "history-transition-" + UUID().uuidString
        await ReviewFixtureTransport.shared.register(token, reviews: [])
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: config)
        let client = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47439/api/v1")!, token: token, session: session)
        let store = OperationHistoryFixture.store("normal"); store.connection = .ready(client)
        await ReviewFixtureTransport.shared.setOperations(token, operations: store.operations)
        await store.operationHistory.load(client: client, paged: false)
        let (host, window) = AppLibraryFixture.mount(ActivityView(store: store).font(EbbTheme.body()).buttonStyle(EbbButtonStyle()), size: CGSize(width: 1112, height: 704))
        defer { window.contentView = nil; session.invalidateAndCancel() }
        let region = CGRect(x: 0, y: 660, width: 500, height: 44)
        let initial = try XCTUnwrap(try RenderedViewText.frames(in: host, labels: ["9 shown"], region: region)["9 shown"])
        let table = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? OperationHistoryContainer }.first)
        let tableFrame = table.convert(table.bounds, to: host)
        let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "ops")
        let task = Task { await store.operationHistory.load(client: client, paged: false) }
        await gate.waitUntilHeld()
        do {
            host.layoutSubtreeIfNeeded()
            let reading = try XCTUnwrap(try RenderedViewText.frames(in: host, labels: ["Refreshing history"], region: region)["Refreshing history"])
            XCTAssertEqual(reading.minX, initial.minX, accuracy: 2)
            XCTAssertEqual(reading.minY, initial.minY, accuracy: 2)
            XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === table })
            XCTAssertEqual(table.convert(table.bounds, to: host), tableFrame)
        } catch {
            await gate.release(); await task.value; await ReviewFixtureTransport.shared.unregister(token)
            throw error
        }
        await gate.release(); await task.value
        await ReviewFixtureTransport.shared.unregister(token)
        await store.stop()
    }
}
