import EbbCore
import Foundation
import XCTest
@testable import EbbDesktop

@MainActor
final class DirectoryLoadingTests: XCTestCase {
    private func client() throws -> EbbClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [DesktopURLProtocol.self]
        return try EbbClient(baseURL: URL(string: "http://127.0.0.1:47340/api/v1")!, token: "fixture", session: URLSession(configuration: config))
    }

    private func query(_ path: String, state: ExploreState, client: EbbClient,
                       source: DirectoryQuery.Source = .live(filter: "", limit: 2000)) -> DirectoryQuery {
        DirectoryQuery(path: path, scanID: "owned", revision: state.directoryRevision,
                       client: ObjectIdentifier(client), source: source)
    }

    func testLateDirectoryResponseCannotReplaceNewerFolder() async throws {
        await DesktopTransport.shared.reset()
        let state = ExploreState(), client = try client()
        let slow = query("/scan/slow", state: state, client: client)
        let pending = Task { await state.loadDirectory(client: client, query: slow) }
        await DesktopTransport.shared.waitUntilHeld()
        await state.loadDirectory(client: client, query: query("/scan/fast", state: state, client: client))
        await DesktopTransport.shared.release()
        await pending.value
        XCTAssertEqual(state.directory.response?.path, "/scan/fast")
        XCTAssertEqual(state.directory.response?.items.first?.alloc, 4096)
        XCTAssertFalse(state.directory.isLoading)
    }

    func testResetInvalidatesAnInflightResponseAndCancellationCanRetry() async throws {
        await DesktopTransport.shared.reset()
        let state = ExploreState(), client = try client()
        let slow = query("/scan/slow", state: state, client: client)
        let pending = Task { await state.loadDirectory(client: client, query: slow) }
        await DesktopTransport.shared.waitUntilHeld()
        state.reset()
        await DesktopTransport.shared.release()
        await pending.value
        XCTAssertNil(state.directory.response)
        let next = query("/scan/retry", state: state, client: client, source: .live(filter: "small", limit: 2000))
        let cancelled = Task { await state.loadDirectory(client: client, query: next) }
        cancelled.cancel()
        await cancelled.value
        XCTAssertFalse(state.directory.isLoading)
        await state.loadDirectory(client: client, query: next)
        XCTAssertEqual(state.directory.response?.path, "/scan/retry")
    }

    func testReadFailureIsNotAnEmptySuccessAndLoadedResponseCanBeRefreshed() async throws {
        await DesktopTransport.shared.reset()
        let state = ExploreState(), client = try client()
        await DesktopTransport.shared.failListing(at: "/scan/bad")
        let bad = query("/scan/bad", state: state, client: client)
        await state.loadDirectory(client: client, query: bad)
        XCTAssertNotNil(state.directory.error(for: bad))
        XCTAssertNil(state.directory.response)
        let good = query("/scan", state: state, client: client)
        await state.loadDirectory(client: client, query: good)
        await state.loadDirectory(client: client, query: good)
        let initial = await DesktopTransport.shared.count("directory")
        XCTAssertEqual(initial, 2)
        state.invalidateDirectory()
        await state.loadDirectory(client: client, query: good)
        XCTAssertNil(state.directory.response, "A retired request must not start after refresh.")
        await state.loadDirectory(client: client, query: query("/scan", state: state, client: client))
        let refreshed = await DesktopTransport.shared.count("directory")
        XCTAssertEqual(refreshed, 3)
    }

    func testScannedListingCachesFolderVisitsAndRejectsAnUnexpectedFolder() async throws {
        await DesktopTransport.shared.reset()
        let state = ExploreState(), client = try client()
        let first = query("/scan/first", state: state, client: client, source: .scanned)
        let next = query("/scan/next", state: state, client: client, source: .scanned)
        await state.loadDirectory(client: client, query: first)
        await DesktopTransport.shared.reportListing(at: first.path)
        await state.loadDirectory(client: client, query: next)
        XCTAssertNotNil(state.directory.error(for: next))
        XCTAssertNil(state.directory.response)
        await DesktopTransport.shared.reportListing(at: nil)
        await state.loadDirectory(client: client, query: next)
        XCTAssertEqual(state.directory.response(for: next)?.items.first?.path, next.path + "/item")
        await state.loadDirectory(client: client, query: first)
        XCTAssertEqual(state.directory.response(for: first)?.items.first?.path, first.path + "/item")
        let calls = await DesktopTransport.shared.count("children")
        XCTAssertEqual(calls, 3)
    }
}
