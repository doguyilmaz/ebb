import Combine
import EbbCore
import Foundation
import XCTest
@testable import EbbDesktop

@MainActor
final class InsightsLoadingTests: XCTestCase {
    private let graph = Data(#"{"total":100,"nodes":[],"links":[]}"#.utf8)
    private let inventory = Data(#"{"projects":7,"nodeModules":400,"cacheBytes":200,"packages":[],"cache":[]}"#.utf8)
    private func fixture(_ body: (EbbStore, EbbClient, EbbClient, String, String) async throws -> Void) async throws {
        let first = "insights-old-" + UUID().uuidString, second = "insights-new-" + UUID().uuidString
        for key in [first, second] {
            await ReviewFixtureTransport.shared.register(key, reviews: [])
            await ReviewFixtureTransport.shared.respondWith(key, path: "/sources", data: graph)
            await ReviewFixtureTransport.shared.respondWith(key, path: "/packages", data: inventory)
        }
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: config); defer { session.invalidateAndCancel() }
        let url = try XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1"))
        let old = try EbbClient(baseURL: url, token: first, session: session), new = try EbbClient(baseURL: url, token: second, session: session)
        let store = EbbStore(); store.connection = .ready(old); store.section = .sources
        store.status = Status(version: "0.8.26", scan: ScanState(running: false), last: Meta(id: "scan", time: "2026-11-14T12:00:00Z", root: "/SampleDisk"), defaultRoot: "/SampleDisk", fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: true)
        do { try await body(store, old, new, first, second) }
        catch { await store.stop(); await ReviewFixtureTransport.shared.unregister(first); await ReviewFixtureTransport.shared.unregister(second); throw error }
        await store.stop(); await ReviewFixtureTransport.shared.unregister(first); await ReviewFixtureTransport.shared.unregister(second)
    }
    func testGraphPublishesWhilePackageMetadataIsHeld() async throws {
        try await fixture { store, _, _, token, _ in
            let ready = expectation(description: "Graph published independently")
            let observation = store.$sources.compactMap { $0 }.first().sink { _ in ready.fulfill() }
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "packages")
            let task = Task { await store.load() }; await gate.waitUntilHeld()
            await fulfillment(of: [ready], timeout: 1)
            XCTAssertNil(store.packages)
            await gate.release(); await task.value; withExtendedLifetime(observation) {}
        }
    }
    func testPackagesPublishWhileGraphIsHeld() async throws {
        try await fixture { store, _, _, token, _ in
            let ready = expectation(description: "Packages published independently")
            let observation = store.$packages.compactMap { $0 }.first().sink { _ in ready.fulfill() }
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "sources")
            let task = Task { await store.load() }; await gate.waitUntilHeld()
            await fulfillment(of: [ready], timeout: 1)
            XCTAssertNil(store.sources)
            await gate.release(); await task.value; withExtendedLifetime(observation) {}
        }
    }
    func testPackageFailureKeepsTheGraphAndRetriesWithoutCachingPartialSuccess() async throws {
        try await fixture { store, _, _, token, _ in
            await ReviewFixtureTransport.shared.respondWith(token, path: "/packages", status: 503, data: Data(#"{"error":"Package metadata unavailable"}"#.utf8))
            await store.load(); XCTAssertEqual(store.sources?.total, 100); XCTAssertNil(store.error)
            XCTAssertEqual(store.packagePhase.error, "Package metadata unavailable"); XCTAssertEqual(store.sourcePhase, .ready)
            await ReviewFixtureTransport.shared.respondWith(token, path: "/packages", data: inventory)
            await store.load(); XCTAssertEqual(store.packages?.projects, 7); XCTAssertEqual(store.packagePhase, .ready)
        }
    }
    func testGraphFailureKeepsPackagesAndRefreshFailureRetainsTheKnownInventory() async throws {
        try await fixture { store, _, _, token, _ in
            await store.load()
            await ReviewFixtureTransport.shared.respondWith(token, path: "/sources", status: 503, data: Data(#"{"error":"Graph unavailable"}"#.utf8))
            await store.load(force: true); XCTAssertEqual(store.packages?.projects, 7); XCTAssertEqual(store.sources?.total, 100); XCTAssertNil(store.error)
        }
    }
    func testRetiredConnectionDoesNotPublishSourcesOrPackages() async throws {
        try await fixture { store, _, new, token, _ in
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "sources")
            let task = Task { await store.load() }; await gate.waitUntilHeld()
            store.connection = .ready(new)
            await gate.release(); await task.value
            XCTAssertNil(store.sources)
        }
    }
    func testLeavingThePageCancelsReadsWithoutPublishingTheirHeldResults() async throws {
        try await fixture { store, _, _, token, _ in
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "sources")
            let task = Task { await store.load() }; await gate.waitUntilHeld()
            store.section = .settings; await gate.release(); await task.value
            XCTAssertNil(store.sources); XCTAssertNil(store.error); XCTAssertFalse(store.loading)
        }
    }
    func testCallerCancellationRetiresLoadingFeedbackWithoutAnError() async throws {
        try await fixture { store, _, _, token, _ in
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "packages")
            let task = Task { await store.load() }; await gate.waitUntilHeld()
            task.cancel(); await task.value; await gate.release()
            XCTAssertFalse(store.packagePhase.isLoading); XCTAssertFalse(store.sourcePhase.isLoading); XCTAssertFalse(store.loading); XCTAssertNil(store.error)
        }
    }
    func testStopRetiresLoadingFeedbackAndTheOwnedPageRequest() async throws {
        try await fixture { store, _, _, token, _ in
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "packages")
            let task = Task { await store.load() }; await gate.waitUntilHeld()
            await store.stop(); await task.value; await gate.release()
            XCTAssertFalse(store.packagePhase.isLoading); XCTAssertFalse(store.sourcePhase.isLoading); XCTAssertFalse(store.loading); XCTAssertNil(store.error)
        }
    }

}
