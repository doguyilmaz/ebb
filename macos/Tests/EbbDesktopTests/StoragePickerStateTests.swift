import EbbCore
import Foundation
import XCTest
@testable import EbbDesktop

@MainActor
final class StoragePickerStateTests: XCTestCase {
    func testPaletteHandoffOpensSourceChoiceAndStopDropsPendingIntake() async {
        let store = EbbStore()
        store.showCommands = true
        store.choosePaletteCommand(.chooseFolder)
        XCTAssertFalse(store.showStoragePicker)
        XCTAssertTrue(store.finishPaletteDismissal())
        XCTAssertTrue(store.showStoragePicker)
        store.pendingStorageAction = .chooseFolder
        await store.stop()
        XCTAssertFalse(store.showStoragePicker)
        XCTAssertNil(store.pendingStorageAction)
    }

    private func client(_ token: String) throws -> (EbbClient, URLSession) {
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: config)
        return (try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: token, session: session), session)
    }

    func testSelectionRechecksIdentityAndDoesNotWriteOrScan() async throws {
        let token = "ebb.storage.\(UUID())"
        await ReviewFixtureTransport.shared.register(token, reviews: [])
        await ReviewFixtureTransport.shared.respondWith(token, path: "/storage/locations", data: try StoragePickerFixture.data())
        let (client, session) = try client(token); defer { session.invalidateAndCancel() }
        let state = StoragePickerState()
        await state.load(client: client)
        let folder = try XCTUnwrap(state.phase.sources.last)
        state.selectedID = folder.id
        let accepted = await state.prepareSelection(client: client)
        XCTAssertEqual(accepted, folder.path)
        await ReviewFixtureTransport.shared.respondWith(token, path: "/storage/locations", data: try StoragePickerFixture.data(identity: "replacement"))
        let rejected = await state.prepareSelection(client: client)
        XCTAssertNil(rejected); XCTAssertNil(state.selectedID); XCTAssertNotNil(state.actionMessage); XCTAssertFalse(state.checking)
        let writes = await ReviewFixtureTransport.shared.writes(token)
        XCTAssertTrue(writes.isEmpty)
        await ReviewFixtureTransport.shared.unregister(token)
    }

    func testUnavailableFoldersNeverBecomeScanChoices() async throws {
        let token = "ebb.storage-unavailable.\(UUID())"
        await ReviewFixtureTransport.shared.register(token, reviews: [])
        let (client, session) = try client(token); defer { session.invalidateAndCancel() }
        let state = StoragePickerState()
        for availability in ["placeholder", "unverified", "future-unknown-state"] {
            await ReviewFixtureTransport.shared.respondWith(token, path: "/storage/locations", data: try StoragePickerFixture.data(state: availability))
            await state.load(client: client)
            state.selectedID = state.phase.sources.last?.id
            XCTAssertFalse(try XCTUnwrap(state.selected).canScan)
            let readsBefore = await ReviewFixtureTransport.shared.reads(token)
            let path = await state.prepareSelection(client: client)
            let readsAfter = await ReviewFixtureTransport.shared.reads(token)
            XCTAssertNil(path); XCTAssertEqual(readsBefore, readsAfter)
        }
        await ReviewFixtureTransport.shared.unregister(token)
    }

    func testOnlyAnOlderEndpointFallsBackToDisks() async throws {
        let token = "ebb.storage-fallback.\(UUID())"
        await ReviewFixtureTransport.shared.register(token, reviews: [])
        let (client, session) = try client(token); defer { session.invalidateAndCancel() }
        let state = StoragePickerState()
        for status in [403, 503] {
            await ReviewFixtureTransport.shared.respondWith(token, path: "/storage/locations", status: status, data: Data(#"{"error":"Fixture access failure"}"#.utf8))
            await state.load(client: client)
            guard case .failed = state.phase else { return XCTFail("\(status) must remain visible") }
            let reads = await ReviewFixtureTransport.shared.reads(token)
            XCTAssertFalse(reads.contains("volumes"))
        }
        await ReviewFixtureTransport.shared.respondWith(token, path: "/storage/locations", status: 404, data: Data(#"{"error":"no such endpoint"}"#.utf8))
        await ReviewFixtureTransport.shared.respondWith(token, path: "/volumes", data: Data("[]".utf8))
        await state.load(client: client)
        guard case .ready(_, let legacy) = state.phase else { return XCTFail("older service should retain disk selection") }
        XCTAssertTrue(legacy)
        await ReviewFixtureTransport.shared.unregister(token)
    }

    func testLateReadCannotReplaceNewConnectionOrDismissedSelection() async throws {
        let oldToken = "ebb.storage-old.\(UUID())", newToken = "ebb.storage-new.\(UUID())"
        for token in [oldToken, newToken] {
            await ReviewFixtureTransport.shared.register(token, reviews: [])
            await ReviewFixtureTransport.shared.respondWith(token, path: "/storage/locations", data: try StoragePickerFixture.data(identity: token))
        }
        let (old, oldSession) = try client(oldToken), (new, newSession) = try client(newToken)
        defer { oldSession.invalidateAndCancel(); newSession.invalidateAndCancel() }
        let state = StoragePickerState()
        let gate = await ReviewFixtureTransport.shared.hold(oldToken, endpoint: "locations")
        let pending = Task { await state.load(client: old) }
        await gate.waitUntilHeld()
        await state.load(client: new)
        let current = state.phase
        await gate.release(); await pending.value
        XCTAssertEqual(state.phase, current)
        state.selectedID = state.phase.sources.last?.id
        let selectionGate = await ReviewFixtureTransport.shared.hold(newToken, endpoint: "locations")
        let selection = Task { await state.prepareSelection(client: new) }
        await selectionGate.waitUntilHeld()
        state.invalidate()
        await selectionGate.release()
        let result = await selection.value
        XCTAssertNil(result); XCTAssertFalse(state.checking)
        for token in [oldToken, newToken] { await ReviewFixtureTransport.shared.unregister(token) }
    }

    func testRefreshRetainsPresentedRowsUntilResponseAndClearsChangedChoice() async throws {
        let token = "ebb.storage-refresh.\(UUID())"
        await ReviewFixtureTransport.shared.register(token, reviews: [])
        await ReviewFixtureTransport.shared.respondWith(token, path: "/storage/locations", data: try StoragePickerFixture.data())
        let (client, session) = try client(token); defer { session.invalidateAndCancel() }
        let state = StoragePickerState()
        await state.load(client: client)
        state.selectedID = state.phase.sources.last?.id
        let before = state.phase, selection = state.selected
        let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "locations")
        let refresh = Task { await state.load(client: client) }
        await gate.waitUntilHeld()
        XCTAssertEqual(state.phase, before); XCTAssertEqual(state.selected, selection); XCTAssertTrue(state.refreshing)
        await ReviewFixtureTransport.shared.respondWith(token, path: "/storage/locations", data: try StoragePickerFixture.data(identity: "replaced"))
        await gate.release(); await refresh.value
        XCTAssertNil(state.selectedID); XCTAssertNotNil(state.actionMessage); XCTAssertFalse(state.refreshing)
        await ReviewFixtureTransport.shared.unregister(token)
    }
}
