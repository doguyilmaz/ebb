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

    func testLateDirectoryResponseCannotReplaceNewerFolder() async throws {
        await DesktopTransport.shared.reset()
        let state = ExploreState(), client = try client()
        let pending = Task { await state.loadDirectory(client: client, key: "slow", query: "/directory?path=/scan/slow") }
        await DesktopTransport.shared.waitUntilHeld()
        await state.loadDirectory(client: client, key: "fast", query: "/directory?path=/scan/fast")
        await DesktopTransport.shared.release()
        await pending.value
        XCTAssertEqual(state.directory.response?.path, "/scan/fast")
        XCTAssertEqual(state.directory.response?.items.first?.alloc, 4096)
        XCTAssertFalse(state.directory.isLoading)
    }

    func testResetInvalidatesAnInflightResponseAndCancellationCanRetry() async throws {
        await DesktopTransport.shared.reset()
        let state = ExploreState(), client = try client()
        let pending = Task { await state.loadDirectory(client: client, key: "slow", query: "/directory?path=/scan/slow") }
        await DesktopTransport.shared.waitUntilHeld()
        state.reset()
        await DesktopTransport.shared.release()
        await pending.value
        XCTAssertNil(state.directory.response)
        let cancelled = Task { await state.loadDirectory(client: client, key: "retry", query: "/directory?path=/scan/retry", debounce: true) }
        cancelled.cancel()
        await cancelled.value
        XCTAssertFalse(state.directory.isLoading)
        await state.loadDirectory(client: client, key: "retry", query: "/directory?path=/scan/retry")
        XCTAssertEqual(state.directory.response?.path, "/scan/retry")
    }

    func testReadFailureIsNotAnEmptySuccessAndLoadedResponseCanBeRefreshed() async throws {
        await DesktopTransport.shared.reset()
        let state = ExploreState(), client = try client()
        await state.loadDirectory(client: client, key: "bad", query: "/bad-endpoint")
        XCTAssertNotNil(state.directory.error)
        XCTAssertNil(state.directory.response)
        await state.loadDirectory(client: client, key: "good", query: "/directory?path=/scan")
        await state.loadDirectory(client: client, key: "good", query: "/directory?path=/scan")
        let initial = await DesktopTransport.shared.count("directory")
        XCTAssertEqual(initial, 1)
        await state.loadDirectory(client: client, key: "good", query: "/directory?path=/scan", force: true)
        let refreshed = await DesktopTransport.shared.count("directory")
        XCTAssertEqual(refreshed, 2)
    }
}
