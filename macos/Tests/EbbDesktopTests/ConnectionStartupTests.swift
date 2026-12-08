import AppKit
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
    private func status(rootIdentity: String? = nil, id: String = "saved") -> Status {
        Status(version: "0.8.25", scan: ScanState(running: false),
               last: Meta(id: id, time: "2026-11-14T12:00:00Z", root: "/SampleDisk", rootIdentity: rootIdentity),
               defaultRoot: "/SampleDisk", fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: true)
    }

    private func snapshot(_ token: String, capabilities: [String], running: Bool = false, malformed: Bool = false, rootIdentity: String? = nil) async throws {
        let initial = status(rootIdentity: rootIdentity)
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

    func testMissingSavedLocationCheckDoesNotBlockStartupOrSubmitAScan() async throws {
        try await fixture { store, client, token in
            try await snapshot(token, capabilities: ["bound-scan-root-v1"], rootIdentity: "saved-identity")
            await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/selection", status: 409,
                data: Data(#"{"code":"scan-location-unavailable","error":"Fixture disk is absent"}"#.utf8))
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "selection")
            let opened = expectation(description: "Saved scan available before location check completes")
            let connecting = Task { await store.connect(); opened.fulfill() }
            await fulfillment(of: [opened], timeout: 1)
            XCTAssertTrue(store.client === client)
            XCTAssertEqual(store.status?.last, status(rootIdentity: "saved-identity").last)
            XCTAssertNil(store.liveScan.savedLocationIssue)
            await gate.release()
            await connecting.value
            await store.savedLocationCheck?.value

            XCTAssertEqual(store.liveScan.savedLocationIssue, .unavailable("/SampleDisk"))
            XCTAssertEqual(store.status?.last?.id, "saved")
            XCTAssertNil(store.error)
            await store.scanCurrentLocation()
            XCTAssertTrue(store.showStoragePicker)
            let writes = await ReviewFixtureTransport.shared.requests(token).filter { $0.method == "POST" }
            XCTAssertEqual(writes.map(\.path), ["/api/v1/storage/selection"])
            let body = try JSONSerialization.jsonObject(with: XCTUnwrap(writes.first?.body)) as? [String: Any]
            XCTAssertEqual(body?["path"] as? String, "/SampleDisk")
            XCTAssertEqual(body?["expectedRootIdentity"] as? String, "saved-identity")
            XCTAssertEqual(body?["reportLocationReason"] as? Bool, true)
        }
    }

    func testStartupProbeOnlyReportsEvidenceAboutTheSavedSource() async throws {
        let cases: [(Int, String, SavedLocationIssue?)] = [
            (200, #"{"path":"/SampleDisk","identity":"saved-identity"}"#, nil),
            (200, #"{"path":"/SampleDisk","identity":"replacement"}"#, .changed("/SampleDisk")),
            (200, #"{"path":"/different","identity":"other"}"#, .unverified("/SampleDisk")),
            (200, #"{"path":"/SampleDisk","identity":""}"#, .unverified("/SampleDisk")),
            (409, #"{"code":"scan-location-changed","error":"Fixture disk was replaced"}"#, .changed("/SampleDisk")),
            (503, #"{"error":"Fixture service is busy"}"#, .unverified("/SampleDisk")),
            (404, #"{"error":"Fixture uses an older route"}"#, .unverified("/SampleDisk")),
        ]
        for (response, payload, expected) in cases {
            try await fixture { store, _, token in
                try await snapshot(token, capabilities: ["bound-scan-root-v1"], rootIdentity: "saved-identity")
                await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/selection", status: response,
                    data: Data(payload.utf8))
                await store.connect()
                await store.savedLocationCheck?.value
                let requests = await ReviewFixtureTransport.shared.requests(token)
                XCTAssertEqual(requests.filter { $0.path == "/api/v1/storage/selection" }.count, 1)
                XCTAssertEqual(store.liveScan.savedLocationIssue, expected, payload)
                XCTAssertNil(store.error)
            }
        }
    }

    func testLocationProbeCannotOverwriteANewSnapshotOrConnection() async throws {
        for replaceConnection in [false, true] {
            try await fixture { store, _, token in
                try await snapshot(token, capabilities: ["bound-scan-root-v1"], rootIdentity: "saved-identity")
                await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/selection", status: 409,
                    data: Data(#"{"code":"scan-location-changed","error":"Stale location response"}"#.utf8))
                let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "selection")
                await store.connect()
                let check = try XCTUnwrap(store.savedLocationCheck)
                await gate.waitUntilHeld()
                if replaceConnection { store.connection = .opening }
                else { store.accept(status(rootIdentity: "new-identity", id: "new")) }
                await gate.release()
                await check.value
                XCTAssertTrue(check.isCancelled)
                XCTAssertNil(store.liveScan.savedLocationIssue)
                XCTAssertNil(store.savedLocationCheck)
            }
        }
    }

    func testStartupSkipsLegacyAndUnboundSnapshots() async throws {
        for (capabilities, identity) in [(["bound-scan-root-v1"], nil), ([], "saved-identity")] as [([String], String?)] {
            try await fixture { store, _, token in
                try await snapshot(token, capabilities: capabilities, rootIdentity: identity)
                await store.connect()
                XCTAssertNil(store.savedLocationCheck)
                let requests = await ReviewFixtureTransport.shared.requests(token)
                XCTAssertFalse(requests.contains { $0.path == "/api/v1/storage/selection" })
            }
        }
    }

    func testTheMountedDesktopRechecksAnUnavailableBoundLocationOnActivation() async throws {
        try await fixture { store, client, token in
            store.status = status(rootIdentity: "saved-identity")
            store.connection = .ready(client)
            store.engineCapabilities.insert("bound-scan-root-v1")
            store.liveScan.savedLocationIssue = .unavailable("/SampleDisk")
            // Mount the window with its saved reads ready, so only activation
            // can initiate the metadata check.
            store.overviewReads = Dictionary(uniqueKeysWithValues: OverviewReadPart.allCases.map { ($0, .ready) })
            let (_, window) = AppLibraryFixture.mount(DesktopView(store: store))
            defer { window.contentView = nil }
            await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/selection",
                data: Data(#"{"path":"/SampleDisk","identity":"saved-identity","readable":true}"#.utf8))
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "selection")
            NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: NSApplication.shared)
            let check = try XCTUnwrap(store.savedLocationCheck)
            await gate.waitUntilHeld()
            XCTAssertTrue(store.liveScan.checkingSavedLocation)
            await gate.release()
            await check.value
            XCTAssertNil(store.currentSavedLocationIssue)
            XCTAssertEqual(store.status?.last?.id, "saved")
            let writes = await ReviewFixtureTransport.shared.requests(token).filter { $0.method == "POST" }
            XCTAssertEqual(writes.map(\.path), ["/api/v1/storage/selection"])
        }
    }
}
