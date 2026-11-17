import EbbCore
import Foundation
import XCTest
@testable import EbbDesktop

@MainActor
final class PreferencesSaveTests: XCTestCase {
    func testFailedSaveKeepsDraftAndSuccessfulRetryAcceptsOnlyTheServerResult() async throws {
        let token = "ebb.preferences-save.\(UUID())"
        await ReviewFixtureTransport.shared.register(token, reviews: [])
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let store = EbbStore(), state = store.preferencesState
        store.connection = .ready(try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: token, session: session))
        let original = Settings(root: "/owned/original", threads: 0, staleDays: 90, largeFile: "1GB", protect: ["~/Documents/**"], backgroundScans: true, lowSpaceGb: 20)
        store.settings = original; state.accept(original)
        state.root = "/owned/draft"; state.addProtection("~/Projects/**")
        let draft = try XCTUnwrap(state.draft)
        await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/settings", status: 503, data: Data(#"{"error":"Fixture preferences unavailable","code":"fixture"}"#.utf8))
        await state.save(using: store)
        XCTAssertEqual(state.draft, draft); XCTAssertTrue(state.dirty); XCTAssertFalse(state.saved); XCTAssertFalse(state.saving)
        XCTAssertTrue(state.saveError?.contains("Fixture preferences unavailable") == true)
        let accepted = Settings(root: "/owned/draft", threads: 0, staleDays: 90, largeFile: "1GiB", protect: draft.protect, backgroundScans: true, lowSpaceGb: 20)
        await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/settings", data: try JSONEncoder().encode(accepted))
        await state.save(using: store)
        XCTAssertEqual(state.draft, accepted); XCTAssertFalse(state.dirty); XCTAssertTrue(state.saved); XCTAssertNil(state.saveError)
        let writes = await ReviewFixtureTransport.shared.writes(token); XCTAssertEqual(writes, ["settings", "settings"])
        await store.stop(); await ReviewFixtureTransport.shared.unregister(token)
    }

    func testConnectionChangeDuringSaveRetainsDraftWithoutClaimingSuccess() async throws {
        let token = "ebb.preferences-change.\(UUID())"
        await ReviewFixtureTransport.shared.register(token, reviews: [])
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: config); defer { session.invalidateAndCancel() }
        let client = try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: token, session: session)
        let store = EbbStore(), state = store.preferencesState; store.connection = .ready(client)
        let original = Settings(root: "/owned/original", threads: 0, staleDays: 90, largeFile: "1GB", protect: ["~/Documents/**"], backgroundScans: true, lowSpaceGb: 20)
        store.settings = original; state.accept(original); state.root = "/owned/draft"
        let draft = try XCTUnwrap(state.draft)
        await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/settings", data: try JSONEncoder().encode(draft))
        let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "settings")
        let task = Task { await state.save(using: store) }; await gate.waitUntilHeld()
        XCTAssertTrue(state.saving)
        await state.save(using: store)
        store.connection = .failed("Fixture replacement")
        await gate.release(); await task.value
        XCTAssertEqual(state.draft, draft); XCTAssertTrue(state.dirty); XCTAssertFalse(state.saving); XCTAssertFalse(state.saved)
        XCTAssertTrue(state.saveError?.contains("connection changed") == true)
        let writes = await ReviewFixtureTransport.shared.writes(token); XCTAssertEqual(writes, ["settings"])
        await store.stop(); await ReviewFixtureTransport.shared.unregister(token)
    }

    func testInvalidNumericDraftCannotSendThePreviousValueAndCorrectionSavesExactlyOnce() async throws {
        let token = "ebb.preferences-invalid.\(UUID())"
        await ReviewFixtureTransport.shared.register(token, reviews: [])
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: config); defer { session.invalidateAndCancel() }
        let store = EbbStore(), state = store.preferencesState
        store.connection = .ready(try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: token, session: session))
        let original = Settings(root: "/owned/original", threads: 0, staleDays: 90, largeFile: "1GB", protect: ["~/Documents/**"], backgroundScans: true, lowSpaceGb: 20)
        store.settings = original; state.accept(original); state.root = "/owned/edited"
        state.staleDays = "not a number"
        await state.save(using: store)
        XCTAssertNil(state.draft); XCTAssertFalse(state.saving); XCTAssertFalse(state.saved)
        var writes = await ReviewFixtureTransport.shared.writes(token); XCTAssertTrue(writes.isEmpty)
        state.staleDays = "120"; state.lowSpace = "100001"
        await state.save(using: store)
        writes = await ReviewFixtureTransport.shared.writes(token); XCTAssertTrue(writes.isEmpty)
        state.lowSpace = "35"
        let corrected = try XCTUnwrap(state.draft)
        XCTAssertEqual(corrected.staleDays, 120); XCTAssertEqual(corrected.lowSpaceGb, 35)
        XCTAssertEqual(corrected.root, "/owned/edited"); XCTAssertEqual(corrected.protect, original.protect)
        await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/settings", data: try JSONEncoder().encode(corrected))
        await state.save(using: store)
        writes = await ReviewFixtureTransport.shared.writes(token); XCTAssertEqual(writes, ["settings"])
        let requests = await ReviewFixtureTransport.shared.requests(token)
        let posts = requests.filter { $0.method == "POST" && $0.path.hasSuffix("/settings") }
        XCTAssertEqual(posts.count, 1)
        XCTAssertEqual(try JSONDecoder().decode(Settings.self, from: XCTUnwrap(posts.first).body), corrected)
        XCTAssertEqual(state.draft, corrected); XCTAssertFalse(state.dirty); XCTAssertTrue(state.saved)
        await store.stop(); await ReviewFixtureTransport.shared.unregister(token)
    }

}
