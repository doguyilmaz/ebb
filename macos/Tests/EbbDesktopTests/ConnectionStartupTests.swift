import EbbCore
import Foundation
import XCTest
@testable import EbbDesktop

@MainActor
final class ConnectionStartupTests: XCTestCase {
    private let capability = "review-lifecycle-v1"
    private func fixture(_ body: (EbbStore, EbbClient, String) async throws -> Void) async throws {
        let token = "startup-" + UUID().uuidString
        await ReviewFixtureTransport.shared.register(token, reviews: [])
        let configuration = URLSessionConfiguration.ephemeral; configuration.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let client = try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: token, session: session)
        let store = EbbStore(connectionProvider: { client })
        try await respond(token, path: "/health", value: Health(ok: true, version: "0.8.25", allowed: true, capabilities: [capability]))
        try await respond(token, path: "/duplicates/current", value: DuplicatesState(running: true))
        do { try await body(store, client, token) }
        catch { await store.stop(); await ReviewFixtureTransport.shared.unregister(token); throw error }
        await store.stop(); await ReviewFixtureTransport.shared.unregister(token)
    }
    private func respond<T: Encodable>(_ token: String, path: String, value: T) async throws {
        await ReviewFixtureTransport.shared.respondWith(token, path: path, data: try JSONEncoder().encode(value))
    }
    private func snapshot(_ token: String, capabilities: [String], running: Bool = false, malformed: Bool = false) async throws {
        let initial = Status(version: "0.8.25", scan: ScanState(running: false), last: Meta(id: "saved", time: "2026-11-14T12:00:00Z", root: "/SampleDisk"), defaultRoot: "/SampleDisk", fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: true)
        var data = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(initial)) as? [String: Any])
        data["connection"] = malformed ? ["capabilities": capabilities] : ["capabilities": capabilities, "duplicates": ["running": running, "stopped": false, "progress": NSNull()]]
        await ReviewFixtureTransport.shared.respondWith(token, path: "/status", data: try JSONSerialization.data(withJSONObject: data))
    }
    func testCompleteSnapshotSuppliesCapabilitiesAndActivityWithoutOtherProbes() async throws {
        try await fixture { store, client, token in
            try await snapshot(token, capabilities: [capability], running: true)
            await ReviewFixtureTransport.shared.respondWith(token, path: "/health", status: 503, data: Data(#"{"error":"unused probe"}"#.utf8))
            await ReviewFixtureTransport.shared.respondWith(token, path: "/duplicates/current", status: 503, data: Data(#"{"error":"unused probe"}"#.utf8))
            await store.connect()
            XCTAssertTrue(store.client === client)
            XCTAssertEqual(store.engineCapabilities, [capability])
            XCTAssertTrue(store.duplicateRunning && store.working)
            XCTAssertNil(store.duplicates?.result)
            let reads = await ReviewFixtureTransport.shared.reads(token)
            XCTAssertFalse(reads.contains("health")); XCTAssertFalse(reads.contains("current"))
        }
    }
    func testEmptySnapshotCapabilitiesAreAuthoritative() async throws {
        try await fixture { store, _, token in
            try await snapshot(token, capabilities: [])
            await store.connect()
            XCTAssertTrue(store.engineCapabilities.isEmpty)
            XCTAssertFalse(store.supportsReviewLifecycle)
            let reads = await ReviewFixtureTransport.shared.reads(token)
            XCTAssertFalse(reads.contains("health"))
        }
    }
    func testSnapshotDoesNotWaitForAnUnusedHealthResponse() async throws {
        try await fixture { store, client, token in
            try await snapshot(token, capabilities: [capability])
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "health")
            let opened = expectation(description: "Snapshot connection opened independently of old probe")
            let task = Task { await store.connect(); opened.fulfill() }
            await fulfillment(of: [opened], timeout: 1)
            await gate.release(); await task.value
            XCTAssertTrue(store.client === client)
        }
    }
    func testLegacyStatusRetainsItsCapabilityAndActivityFallback() async throws {
        try await fixture { store, client, token in
            await store.connect()
            XCTAssertTrue(store.client === client)
            XCTAssertTrue(store.supportsReviewLifecycle && store.duplicateRunning)
            let reads = await ReviewFixtureTransport.shared.reads(token)
            XCTAssertTrue(reads.contains("status") && reads.contains("health") && reads.contains("current"))
        }
    }
    func testMalformedSnapshotDoesNotSilentlyBecomeALegacyConnection() async throws {
        try await fixture { store, _, token in
            try await snapshot(token, capabilities: [capability], malformed: true)
            await store.connect()
            XCTAssertNil(store.client)
            if case .failed = store.connection {} else { XCTFail("Incomplete connection metadata must be refused") }
        }
    }
    func testStatusFailureStillRefusesStartup() async throws {
        try await fixture { store, _, token in
            await ReviewFixtureTransport.shared.respondWith(token, path: "/status", status: 503, data: Data(#"{"error":"Status unavailable"}"#.utf8))
            await store.connect()
            XCTAssertNil(store.client)
            if case .failed(let message) = store.connection { XCTAssertEqual(message, "Status unavailable") }
            else { XCTFail("Essential status failure must refuse startup") }
        }
    }
}
