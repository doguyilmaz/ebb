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

    func testQueryChangesImmediatelyRemovePreviouslySelectableFiles() async throws {
        await DesktopTransport.shared.reset()
        let state = PaletteSearchState()
        state.query = "alpha"
        await state.search(client: try client(), hasScan: true)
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
        let old = Task { await state.search(client: client, hasScan: true) }
        await DesktopTransport.shared.waitUntilHeld()
        state.query = "fresh"
        await state.search(client: client, hasScan: true)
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
        await state.search(client: try client(), hasScan: false)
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
        let old = Task { await state.search(client: client, hasScan: true) }
        await DesktopTransport.shared.waitUntilHeld()
        state.selectedID = "path:/scan/old.bin"
        state.scope = .tasks
        XCTAssertEqual(state.query, "slow")
        XCTAssertNil(state.selectedID)
        XCTAssertFalse(state.searching)
        await state.search(client: client, hasScan: true)
        state.scope = .places
        await state.search(client: client, hasScan: true)
        let count = await DesktopTransport.shared.count("search")
        XCTAssertEqual(count, 1, "Task and page scopes must not fetch files")
        await DesktopTransport.shared.release()
        await old.value
        XCTAssertTrue(state.files.isEmpty, "A late file response cannot re-enter another scope")
        XCTAssertNil(state.error)
        state.scope = .files
        await state.search(client: client, hasScan: true)
        XCTAssertEqual(state.files.first?.path, "/scan/slow.bin")
    }

    func testDisconnectedSearchIsNotReportedAsNoMatchesAndCanRecover() async throws {
        await DesktopTransport.shared.reset()
        let state = PaletteSearchState()
        state.scope = .files; state.query = "report"
        await state.search(client: nil, hasScan: true)
        XCTAssertNotNil(state.error)
        XCTAssertFalse(state.searching)
        XCTAssertTrue(state.files.isEmpty)
        await state.search(client: try client(), hasScan: true)
        XCTAssertNil(state.error)
        XCTAssertEqual(state.files.first?.path, "/scan/report.bin")
        state.scope = .tasks
        await state.search(client: nil, hasScan: true)
        XCTAssertNil(state.error)
    }
}
