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
        XCTAssertEqual(PaletteCatalog.commands(in: EbbStore(), disks: [], query: state.query).first?.id, "action:apps")
    }
}
