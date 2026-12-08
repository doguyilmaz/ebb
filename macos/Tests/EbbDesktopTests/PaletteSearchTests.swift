import EbbCore
import Foundation
import XCTest
@testable import EbbDesktop

@MainActor
final class PaletteSearchTests: XCTestCase {
    private func client() throws -> EbbClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DesktopURLProtocol.self]
        return try EbbClient(baseURL: URL(string: "http://127.0.0.1:47340/api/v1")!, token: "fixture", session: URLSession(configuration: configuration))
    }

    private let scan = Meta(id: "initial-scan", time: "2026-11-12T10:00:00Z", root: "/scan")

    private func status(for scan: Meta) -> Status {
        Status(version: "0.8.344", scan: .init(running: false), last: scan, defaultRoot: scan.root,
               fullDiskAccess: true, access: .init(kind: "app"), askAvailable: false, sandboxed: true)
    }

    func testReopeningKeepsTheExactFileSearchAndDoesNotRepeatItsRead() async throws {
        await DesktopTransport.shared.reset()
        let store = EbbStore()
        store.connection = .ready(try client())
        store.status = status(for: scan)
        let state = store.paletteSearch
        store.showCommands = true
        state.scope = .files
        state.query = "archive"
        await state.search(source: SavedScanSource(store: store))
        state.selectedID = "path:/scan/archive.bin"

        store.showCommands = false
        store.showCommands = true
        await state.search(source: SavedScanSource(store: store))
        XCTAssertEqual(state.query, "archive")
        XCTAssertEqual(state.scope, .files)
        XCTAssertEqual(state.selectedID, "path:/scan/archive.bin")
        XCTAssertEqual(state.files.map(\.path), ["/scan/archive.bin"])
        let reads = await DesktopTransport.shared.count("search")
        XCTAssertEqual(reads, 1)

        store.connection = .ready(try client())
        XCTAssertTrue(state.files.isEmpty)
        XCTAssertNil(state.selectedID)
        XCTAssertEqual(state.query, "archive")
        XCTAssertEqual(state.scope, .files)
        await state.search(source: SavedScanSource(store: store))
        let updatedReads = await DesktopTransport.shared.count("search")
        XCTAssertEqual(updatedReads, 2)
        await store.stop()
        XCTAssertTrue(state.query.isEmpty)
        XCTAssertEqual(state.scope, .all)
    }

    func testScanChangeWhileClosedRetiresTheOldSearchBeforeReopening() async throws {
        await DesktopTransport.shared.reset()
        let store = EbbStore()
        store.connection = .ready(try client())
        store.status = status(for: scan)
        let state = store.paletteSearch
        state.scope = .files
        state.query = "slow"
        let previous = SavedScanSource(store: store)
        await DesktopTransport.shared.holdPaletteSearch()
        let prior = Task { await state.search(source: previous) }
        await DesktopTransport.shared.waitUntilHeld()
        store.showCommands = false
        store.status = status(for: .init(id: "later-scan", time: scan.time, root: scan.root))
        await DesktopTransport.shared.release(); await prior.value

        XCTAssertTrue(state.files.isEmpty)
        XCTAssertNil(state.selectedID)
        XCTAssertEqual(state.query, "slow")
        XCTAssertEqual(state.scope, .files)
        store.showCommands = true
        await state.search(source: SavedScanSource(store: store))
        XCTAssertEqual(state.files.map(\.path), ["/scan/slow.bin"])
        XCTAssertTrue(state.files(from: previous).isEmpty)
        await store.stop()
    }

    func testQueryChangesImmediatelyRemovePreviouslySelectableFiles() async throws {
        await DesktopTransport.shared.reset()
        let state = PaletteSearchState()
        state.query = "alpha"
        await state.search(source: SavedScanSource(client: try client(), scan: scan))
        XCTAssertEqual(state.files.first?.path, "/scan/alpha.bin")
        state.selectedID = "path:/scan/alpha.bin"
        state.query = "beta"
        XCTAssertTrue(state.files.isEmpty)
        XCTAssertNil(state.selectedID)
        XCTAssertTrue(state.searching)
    }

    func testOlderSlowResponseCannotReplaceTheNewQueryEvenWithoutCancellation() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.holdPaletteSearch()
        let state = PaletteSearchState()
        let client = try client()
        state.query = "slow"
        let old = Task { await state.search(source: SavedScanSource(client: client, scan: scan)) }
        await DesktopTransport.shared.waitUntilHeld()
        state.query = "fresh"
        await state.search(source: SavedScanSource(client: client, scan: scan))
        XCTAssertEqual(state.files.first?.path, "/scan/fresh.bin")
        await DesktopTransport.shared.release()
        await old.value
        XCTAssertEqual(state.files.first?.path, "/scan/fresh.bin")
        XCTAssertFalse(state.searching)
        XCTAssertNil(state.error)
    }

    func testTasksRemainUsableBeforeTheFirstScanWithoutAFileSearchError() async throws {
        await DesktopTransport.shared.reset()
        let state = PaletteSearchState()
        state.query = "uninstall"
        await state.search(source: SavedScanSource(client: try client(), scan: nil))
        let count = await DesktopTransport.shared.count("search")
        XCTAssertEqual(count, 0)
        XCTAssertNil(state.error)
        XCTAssertFalse(state.searching)
        XCTAssertEqual(PaletteCatalog.commands(in: EbbStore(), disks: nil, query: state.query).first?.id, "action:apps")
    }

    func testScopeChangeInvalidatesPendingFilesWithoutLosingTheQuery() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.holdPaletteSearch()
        let state = PaletteSearchState(), client = try client()
        state.scope = .files; state.query = "slow"
        let old = Task { await state.search(source: SavedScanSource(client: client, scan: scan)) }
        await DesktopTransport.shared.waitUntilHeld()
        state.selectedID = "path:/scan/old.bin"
        state.scope = .tasks
        XCTAssertEqual(state.query, "slow")
        XCTAssertNil(state.selectedID)
        XCTAssertFalse(state.searching)
        await state.search(source: SavedScanSource(client: client, scan: scan))
        state.scope = .places
        await state.search(source: SavedScanSource(client: client, scan: scan))
        let count = await DesktopTransport.shared.count("search")
        XCTAssertEqual(count, 1, "Task and page scopes must not fetch files")
        await DesktopTransport.shared.release()
        await old.value
        XCTAssertTrue(state.files.isEmpty, "A late file response cannot re-enter another scope")
        XCTAssertNil(state.error)
        state.scope = .files
        await state.search(source: SavedScanSource(client: client, scan: scan))
        XCTAssertEqual(state.files.first?.path, "/scan/slow.bin")
    }

    func testDisconnectedSearchIsNotReportedAsNoMatchesAndCanRecover() async throws {
        await DesktopTransport.shared.reset()
        let state = PaletteSearchState()
        state.scope = .files; state.query = "report"
        await state.search(source: SavedScanSource(client: nil, scan: scan))
        XCTAssertNotNil(state.error)
        XCTAssertFalse(state.searching)
        XCTAssertTrue(state.files.isEmpty)
        await state.search(source: SavedScanSource(client: try client(), scan: scan))
        XCTAssertNil(state.error)
        XCTAssertEqual(state.files.first?.path, "/scan/report.bin")
        state.scope = .tasks
        await state.search(source: SavedScanSource(client: nil, scan: scan))
        XCTAssertNil(state.error)
    }

    func testFileResultsAreScopedToTheirClientAndScanEvenBeforeAnotherReadStarts() async throws {
        await DesktopTransport.shared.reset()
        let state = PaletteSearchState(), client = try client()
        let source = SavedScanSource(client: client, scan: scan)
        let reconnected = SavedScanSource(client: try self.client(), scan: scan)
        let newerScan = Meta(id: "later-scan", time: scan.time, root: scan.root)
        let newer = SavedScanSource(client: client, scan: newerScan)
        state.query = "next-snapshot"
        await state.search(source: newer)
        XCTAssertEqual(state.files(from: newer).map(\.name), ["next-snapshot.bin"])
        XCTAssertTrue(state.files(from: source).isEmpty)
        XCTAssertTrue(state.files(from: reconnected).isEmpty)

        await state.search(source: source)
        XCTAssertTrue(state.files.isEmpty, "A response from a different scan must never become selectable")
        XCTAssertNotNil(state.error)
        await state.search(source: newer)
        XCTAssertEqual(state.files(from: newer).count, 1)
        XCTAssertNil(state.error)
    }

    func testDeferredChangesKeepTheOriginalLocationAndNeverFallBackToADefault() async throws {
        await DesktopTransport.shared.reset()
        let store = EbbStore(), client = try client()
        store.connection = .ready(client)
        func status(_ last: Meta?) -> Status {
            Status(version: "0.8.228", scan: ScanState(running: false), last: last, defaultRoot: "/other-default",
                   fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: true)
        }
        store.status = status(nil)
        let action = try XCTUnwrap(PaletteCatalog.commands(in: store, disks: nil, query: "check for changes").first)
        action.destination.perform(in: store)
        XCTAssertTrue(store.showStoragePicker)
        await SavedScanSource(store: store).checkChanges(in: store)
        store.status = status(scan)
        let source = SavedScanSource(store: store)
        store.status = status(Meta(id: "later-scan", time: scan.time, root: "/new-location"))
        await source.checkChanges(in: store)
        let unintended = await DesktopTransport.shared.count("scans")
        XCTAssertEqual(unintended, 0)
        XCTAssertNotNil(store.error)

        store.status = status(scan)
        await source.checkChanges(in: store)
        let sent = await DesktopTransport.shared.lastScanRequest()
        XCTAssertEqual(sent?.root, scan.root)
        XCTAssertEqual(sent?.full, false)
        await store.stop()
    }
}
