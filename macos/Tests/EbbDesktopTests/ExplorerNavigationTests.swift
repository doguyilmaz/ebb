import Combine
import EbbCore
import Foundation
import XCTest
@testable import EbbDesktop

@MainActor
final class ExplorerNavigationTests: XCTestCase {
    private func store(root: String = "/scan") throws -> EbbStore {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DesktopURLProtocol.self]
        let client = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47439/api/v1")!, token: "owned-fixture", session: URLSession(configuration: configuration))
        let store = EbbStore(); store.connection = .ready(client)
        store.status = Status(version: "1.0.0", scan: .init(running: false), last: .init(id: "owned", time: "2026-11-15T12:00:00Z", root: root), defaultRoot: root, fullDiskAccess: true, access: .init(kind: "full"), askAvailable: false, sandboxed: true)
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
    func testOpeningEquivalentFolderSpellingsDoesNotReuseTheOtherMap() async throws {
        await DesktopTransport.shared.reset()
        let store = try store(), first = "/scan/caf\u{e9}", second = "/scan/cafe\u{301}"
        await store.openFolder(first)
        await store.openFolder(second)
        XCTAssertEqual(Array(store.browsePath.utf8), Array(second.utf8))
        XCTAssertFalse(store.canUseBrowseChart(at: first, revision: store.resultsRevision))
        await store.openFolder(first)
        XCTAssertEqual(Array(store.browsePath.utf8), Array(first.utf8))
        let reads = await DesktopTransport.shared.count("tree")
        XCTAssertEqual(reads, 2)
        await DesktopTransport.shared.reportTree(at: second)
        await store.load(force: true)
        XCTAssertNotNil(store.exploreState.folderFailure)
        await store.stop()
    }

    func testOlderEngineChartDoesNotRequestTheList() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.holdOverviewRead("children")
        let store = try store()
        store.engineCapabilities = []
        let loaded = expectation(description: "Chart is ready without any legacy List request")
        let subscription = store.$slice.compactMap { $0 }.first { $0.path == "/scan/first" }.sink { _ in loaded.fulfill() }
        let navigation = Task { await store.openFolder("/scan/first") }
        await fulfillment(of: [loaded], timeout: 1)
        let children = await DesktopTransport.shared.count("children")
        XCTAssertEqual(children, 0)
        await DesktopTransport.shared.release()
        await navigation.value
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
        XCTAssertEqual(trees, 2); XCTAssertEqual(legacy, 0)
        let client = try XCTUnwrap(store.client)
        let query = DirectoryQuery(path: store.path, scanID: "owned", revision: store.exploreState.directoryRevision,
                                   client: ObjectIdentifier(client), source: .scanned)
        await store.exploreState.loadDirectory(client: client, query: query)
        XCTAssertEqual(store.exploreState.directory.response(for: query)?.items.first?.path, "/scan/first/item")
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

    func testMacOSAliasesUseTheRecordedFolderAndOneCachedChart() async throws {
        for (root, alternate) in [("/private/var/Scan", "/var/Scan"), ("/tmp/Scan", "/private/tmp/Scan")] {
            await DesktopTransport.shared.reset()
            let store = try store(root: root)
            let folder = root + "/Print #1 + notes"
            await DesktopTransport.shared.reportTree(at: folder)

            await store.openFolder(alternate + "/Print #1 + notes")
            XCTAssertEqual(store.browsePath, folder)
            XCTAssertEqual(store.browseParentPath, root)
            XCTAssertNil(store.exploreState.folderFailure)
            await store.openFolder(folder)
            let requests = await DesktopTransport.shared.count("tree")
            XCTAssertEqual(requests, 1)
            XCTAssertEqual(store.slice?.path, folder)
            await store.stop()
        }
    }

    func testRetryAfterAFailedMapRefreshRequestsTheMapAgain() async throws {
        await DesktopTransport.shared.reset()
        let store = try store()
        let folder = "/scan/first"
        await store.openFolder(folder)
        await DesktopTransport.shared.failTree(true)
        await store.load(force: true)
        XCTAssertEqual(store.exploreState.folderFailure?.path, folder)
        XCTAssertEqual(store.slice?.path, folder)

        await store.openFolder(folder)
        let failedRequests = await DesktopTransport.shared.count("tree")
        XCTAssertEqual(failedRequests, 3, "Retry cannot satisfy a failed refresh with its old cache entry.")
        XCTAssertEqual(store.exploreState.folderFailure?.path, folder)
        XCTAssertNil(store.error)

        await DesktopTransport.shared.failTree(false)
        await store.openFolder(folder)
        XCTAssertNil(store.exploreState.folderFailure)
        let recoveredRequests = await DesktopTransport.shared.count("tree")
        XCTAssertEqual(recoveredRequests, 4)
    }

    func testChartActionsAndResponsesStayWithTheirFolderInTheSameScan() async throws {
        await DesktopTransport.shared.reset()
        let store = try store(), original = "/scan/Originals", child = "/scan/Originals/Print"
        await store.openFolder(original)
        let revision = store.resultsRevision
        XCTAssertTrue(store.canUseBrowseChart(at: original, revision: revision))

        await DesktopTransport.shared.reportTree(at: "/scan/Unrelated")
        await store.openFolder(child)
        XCTAssertEqual(store.browsePath, original)
        XCTAssertEqual(store.exploreState.folderFailure?.path, child)
        XCTAssertNil(store.pages.folders[.init(path: "/scan/Unrelated")])

        await DesktopTransport.shared.reportTree(at: nil)
        await store.openFolder(child)
        XCTAssertEqual(store.resultsRevision, revision)
        XCTAssertFalse(store.canUseBrowseChart(at: original, revision: revision))
        XCTAssertTrue(store.canUseBrowseChart(at: child, revision: revision))
        XCTAssertEqual(store.browseParentPath, original)
        XCTAssertNil(store.exploreState.folderFailure)
        store.section = .overview
        XCTAssertFalse(store.canUseBrowseChart(at: child, revision: revision))
        await store.stop()
    }
    func testFullDirectoryBrowsingStillReadsSmallFilesIndependentlyOfTheGraph() async throws {
        await DesktopTransport.shared.reset()
        let store = try store(); await store.openFolder("/scan/first")
        let client = try XCTUnwrap(store.client)
        let query = DirectoryQuery(path: store.path, scanID: "owned", revision: store.exploreState.directoryRevision,
                                   client: ObjectIdentifier(client), source: .live(filter: "", limit: 2000))
        await store.exploreState.loadDirectory(client: client, query: query)
        XCTAssertEqual(store.exploreState.directory.response?.items.first?.path, "/scan/first/small")
        let directories = await DesktopTransport.shared.count("directory"), legacy = await DesktopTransport.shared.count("children")
        XCTAssertEqual(directories, 1); XCTAssertEqual(legacy, 0)
    }
}
