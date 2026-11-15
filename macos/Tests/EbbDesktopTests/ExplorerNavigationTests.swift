import Combine
import EbbCore
import Foundation
import XCTest
@testable import EbbDesktop

@MainActor
final class ExplorerNavigationTests: XCTestCase {
    private func store() throws -> EbbStore {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DesktopURLProtocol.self]
        let client = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47439/api/v1")!, token: "owned-fixture", session: URLSession(configuration: configuration))
        let store = EbbStore(); store.connection = .ready(client)
        store.status = Status(version: "1.0.0", scan: .init(running: false), last: .init(id: "owned", time: "2026-11-15T12:00:00Z", root: "/scan"), defaultRoot: "/scan", fullDiskAccess: true, access: .init(kind: "full"), askAvailable: false, sandboxed: true)
        store.section = .explore; store.engineCapabilities = ["directory-list-v1"]
        return store
    }
    func testDirectoryCapableNavigationDoesNotWaitForOrRequestTheUnusedLegacyListing() async throws {
        await DesktopTransport.shared.reset()
        let store = try store(), ready = expectation(description: "Chart publishes without releasing the unused children response")
        let subscription = store.$slice.compactMap { $0 }.first { $0.path == "/scan/slow" }.sink { _ in ready.fulfill() }
        let navigation = Task { await store.openFolder("/scan/slow") }
        await fulfillment(of: [ready], timeout: 1)
        let count = await DesktopTransport.shared.count("children")
        XCTAssertEqual(count, 0, "Directory-capable file browsing owns its separate listing request")
        await DesktopTransport.shared.release(); await navigation.value
        XCTAssertEqual(store.path, "/scan/slow"); XCTAssertEqual(store.slice?.path, "/scan/slow")
        XCTAssertFalse(store.loading); XCTAssertNil(store.error)
        withExtendedLifetime(subscription) {}
    }
    func testDirectoryCapableCacheKeepsSelectionAndLoadsLegacyRowsAfterACapabilityChange() async throws {
        await DesktopTransport.shared.reset()
        let store = try store()
        await store.openFolder("/scan/first")
        store.selectedPaths = ["/scan/first/item"]
        await store.openFolder("/scan/second"); await store.openFolder("/scan/first")
        var trees = await DesktopTransport.shared.count("tree"), legacy = await DesktopTransport.shared.count("children")
        XCTAssertEqual(trees, 2); XCTAssertEqual(legacy, 0)
        XCTAssertEqual(store.selectedPaths, ["/scan/first/item"])
        store.engineCapabilities = []
        await store.load()
        trees = await DesktopTransport.shared.count("tree"); legacy = await DesktopTransport.shared.count("children")
        XCTAssertEqual(trees, 3); XCTAssertEqual(legacy, 1)
        XCTAssertEqual(store.children.first?.path, "/scan/first/item")
        XCTAssertEqual(store.slice?.path, store.path)
    }
    func testRepeatedActivationSharesThePendingFolderRead() async throws {
        await DesktopTransport.shared.reset(); await DesktopTransport.shared.holdDetail("tree")
        let store = try store()
        let original = Task { await store.openFolder("/scan/slow") }
        await DesktopTransport.shared.waitUntilHeld()
        let started = expectation(description: "Repeated action starts"), completed = expectation(description: "Repeated action waits for the admitted read")
        completed.isInverted = true
        let repeated = Task { started.fulfill(); await store.openFolder("/scan/slow"); completed.fulfill() }
        await fulfillment(of: [started], timeout: 1)
        await fulfillment(of: [completed], timeout: 0.15)
        await DesktopTransport.shared.release(); await original.value; await repeated.value
        let trees = await DesktopTransport.shared.count("tree")
        XCTAssertEqual(trees, 1); XCTAssertEqual(store.path, "/scan/slow"); XCTAssertFalse(store.loading)
    }
    func testFullDirectoryBrowsingStillReadsSmallFilesIndependentlyOfTheGraph() async throws {
        await DesktopTransport.shared.reset()
        let store = try store(); await store.openFolder("/scan/first")
        let client = try XCTUnwrap(store.client)
        await store.exploreState.loadDirectory(client: client, key: "owned", query: "/directory?path=/scan/first", debounce: false)
        XCTAssertEqual(store.exploreState.directory.response?.items.first?.path, "/scan/first/small")
        let directories = await DesktopTransport.shared.count("directory"), legacy = await DesktopTransport.shared.count("children")
        XCTAssertEqual(directories, 1); XCTAssertEqual(legacy, 0)
    }
}
