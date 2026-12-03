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

    func testChangedDestinationDiscardsTheSidebarReadBeforeDisplayingRows() async throws {
        await DesktopTransport.shared.reset()
        let state = ExploreState(), client = try client()
        let old = query("/scan/slow", state: state, client: client)
        state.beginDirectoryEntryRead(client: client, query: old)
        let read = try XCTUnwrap(state.directoryEntryRead)
        await DesktopTransport.shared.waitUntilHeld()
        let next = query("/scan/another", state: state, client: client)
        await state.loadDirectory(client: client, query: next)
        await DesktopTransport.shared.release()
        _ = await read.task.result
        XCTAssertTrue(read.task.isCancelled)
        XCTAssertNil(state.directory.response(for: old))
        XCTAssertEqual(state.directory.response(for: next)?.path, next.path)
    }

    func testTypingSupersedesAnUnsentDirectoryRead() async throws {
        await DesktopTransport.shared.reset()
        let state = ExploreState(), client = try client()
        let path = "/scan"
        await state.loadDirectory(client: client, query: query(path, state: state, client: client))
        let first = query(path, state: state, client: client, source: .live(filter: "s", limit: 2000))
        let last = query(path, state: state, client: client, source: .live(filter: "small", limit: 2000))
        let pending = Task { await state.loadDirectory(client: client, query: first) }
        let deadline = ProcessInfo.processInfo.systemUptime + 2
        while state.requestedDirectory != first && ProcessInfo.processInfo.systemUptime < deadline { await Task.yield() }
        XCTAssertEqual(state.requestedDirectory, first)
        await state.loadDirectory(client: client, query: last)
        await pending.value
        let reads = await DesktopTransport.shared.count("directory")
        XCTAssertEqual(reads, 2)
        XCTAssertNotNil(state.directory.response(for: last))
    }

    func testOpeningAndExpandingSavedFolderFilter() async throws {
        await DesktopTransport.shared.reset()
        let state = ExploreState(), client = try client()
        for index in 0..<5 {
            let path = "/scan/filtered-\(index)"
            for limit in [2000, 4000] {
                let next = query(path, state: state, client: client, source: .live(filter: "small", limit: limit))
                let start = ProcessInfo.processInfo.systemUptime
                await state.loadDirectory(client: client, query: next)
                if ProcessInfo.processInfo.environment["EBB_QA_DIRECTORY_TIMING"] == "1" {
                    print("FILTERED_DIRECTORY", limit, (ProcessInfo.processInfo.systemUptime - start) * 1000)
                }
                XCTAssertEqual(state.directory.response(for: next)?.path, path)
            }
        }
        let reads = await DesktopTransport.shared.count("directory")
        XCTAssertEqual(reads, 10)
    }

    func testEachFolderSpellingOwnsItsFileRowsAndViewState() async throws {
        await DesktopTransport.shared.reset()
        let state = ExploreState(), client = try client()
        let first = "/scan/caf\u{e9}", second = "/scan/cafe\u{301}"
        for source in [DirectoryQuery.Source.live(filter: "", limit: 2000), .scanned] {
            state.reset()
            let a = query(first, state: state, client: client, source: source)
            let b = query(second, state: state, client: client, source: source)
            await state.loadDirectory(client: client, query: a)
            XCTAssertNil(state.directory.response(for: b))
            await state.loadDirectory(client: client, query: b)
            XCTAssertEqual(state.directory.response?.path.utf8.map { $0 }, Array(second.utf8))
            await state.loadDirectory(client: client, query: a)
            XCTAssertEqual(state.directory.response?.path.utf8.map { $0 }, Array(first.utf8))
            state.reset()
            await DesktopTransport.shared.reportListing(at: first)
            let wrong = query(second, state: state, client: client, source: source)
            await state.loadDirectory(client: client, query: wrong)
            XCTAssertNotNil(state.directory.error(for: wrong))
            XCTAssertNil(state.directory.response)
            await DesktopTransport.shared.reportListing(at: nil)
        }
        let large = LargeFilesQuery(path: second, scanID: "owned", revision: 0, client: ObjectIdentifier(client),
                                    minimumBytes: 0, olderThanDays: 0)
        await DesktopTransport.shared.reportFiles(at: first)
        await state.loadLargeFiles(client: client, query: large)
        XCTAssertNotNil(state.largeFiles.failure(for: large))
        XCTAssertNil(state.largeFiles.items(for: large))
        state.setFileFilter("Invoices", at: first)
        state.setContentsFilter("2026", at: first)
        state.rememberTablePosition(120, for: first + "|List", path: first, filter: "")
        XCTAssertEqual(state.fileFilter(at: second), "")
        XCTAssertEqual(state.contentsFilter(at: second), "")
        XCTAssertEqual(state.tablePosition(for: second + "|List", path: second, filter: ""), 0)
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
