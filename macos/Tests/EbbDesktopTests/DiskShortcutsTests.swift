import Combine
import EbbCore
import Foundation
import XCTest
@testable import EbbDesktop

@MainActor
final class DiskShortcutsTests: XCTestCase {
    private let path = "/Volumes/Archive"
    private let original = "mac1:1:2:0:original"
    private let replacement = "mac1:1:2:0:replacement"

    func testDismissedSpotlightCommandSubmitsTheIdentityOfItsPresentedDisk() async throws {
        try await withClient { client, token in
            let state = PaletteSearchState()
            let store = EbbStore()
            store.connection = .ready(client)
            store.showCommands = true
            await respond(token, identity: original)
            await state.loadDisks(client: client)
            let old = try XCTUnwrap(PaletteCatalog.commands(in: store, disks: state.disks, query: "Archive").first)
            XCTAssertEqual(old.title, "Scan Archive")
            store.choosePaletteCommand(old.destination)

            store.status = Status(version: "0.8.220", scan: ScanState(running: false),
                last: Meta(id: "saved", time: "2026-11-25T00:00:00Z", root: path, rootIdentity: original),
                defaultRoot: path, fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: true)
            await respond(token, identity: replacement)
            await state.loadDisks(client: client)
            let fresh = try XCTUnwrap(PaletteCatalog.commands(in: store, disks: state.disks, query: "Archive").first)
            XCTAssertNotEqual(old.id, fresh.id)
            XCTAssertEqual(fresh.title, "Scan Archive", "A same-path replacement is listed even when the previous scan used that path")
            let refusal = expectation(description: "Selected disk identity rejected")
            let observer = store.liveScan.$notice
                .filter { $0 == .locationUnavailable(self.path) }
                .first().sink { _ in refusal.fulfill() }
            defer { observer.cancel() }
            await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/scans", status: 409,
                data: Data(#"{"code":"scan-location-changed","error":"Fixture disk changed"}"#.utf8))
            XCTAssertTrue(store.finishPaletteDismissal())
            await fulfillment(of: [refusal], timeout: 3)

            let writes = await ReviewFixtureTransport.shared.requests(token).filter { $0.method == "POST" }
            XCTAssertEqual(writes.map(\.path), ["/api/v1/storage/scans"])
            let request = try XCTUnwrap(writes.first)
            let body = try XCTUnwrap(JSONSerialization.jsonObject(with: request.body) as? [String: Any])
            XCTAssertEqual(body["root"] as? String, path)
            XCTAssertEqual(body["expectedRootIdentity"] as? String, original)
        }
    }

    func testConnectionsDiskFromPreviousServiceOpensAChooserWithoutStartingWork() async throws {
        try await withClient { originalClient, earlier in
            try await withClient { newClient, current in
                await respond(earlier, identity: original)
                let result = try await DiskShortcuts.load(from: originalClient)
                let disk = try XCTUnwrap(result.rows.first)
                let store = EbbStore()
                store.connection = .ready(newClient)
                XCTAssertTrue(PaletteCatalog.commands(in: store, disks: result, query: "Archive").isEmpty)

                await result.activate(disk, in: store)
                XCTAssertTrue(store.showStoragePicker)
                XCTAssertEqual(store.liveScan.notice, .locationUnavailable(path))
                let earlierWrites = await ReviewFixtureTransport.shared.writes(earlier)
                let currentWrites = await ReviewFixtureTransport.shared.writes(current)
                XCTAssertTrue(earlierWrites.isEmpty && currentWrites.isEmpty)
            }
        }
    }

    func testLegacyAndNetworkDiskRowsRequireAnExplicitSelection() async throws {
        try await withClient { client, token in
            let store = EbbStore()
            store.connection = .ready(client)
            // Legacy data remains display-only even if it happens to contain an identity.
            await respond(token, identity: original, endpoint: "/volumes")
            let legacy = try await DiskShortcuts.load(from: client)
            XCTAssertEqual(PaletteCatalog.commands(in: store, disks: legacy, query: "Archive").first?.title, "Choose Archive")
            await legacy.activate(try XCTUnwrap(legacy.rows.first), in: store)
            XCTAssertTrue(store.showStoragePicker)

            store.showStoragePicker = false
            await respond(token, identity: original, network: true)
            let network = try await DiskShortcuts.load(from: client)
            XCTAssertEqual(PaletteCatalog.commands(in: store, disks: network, query: "Archive").first?.title, "Choose Archive")
            await network.activate(try XCTUnwrap(network.rows.first), in: store)
            XCTAssertTrue(store.showStoragePicker)
            let writes = await ReviewFixtureTransport.shared.writes(token)
            XCTAssertTrue(writes.isEmpty)
        }
    }

    func testASlowDiskListCannotRepublishAfterConnectionChange() async throws {
        try await withClient { originalClient, earlier in
            try await withClient { newClient, current in
                await respond(earlier, identity: original)
                await respond(current, identity: replacement)
                let gate = await ReviewFixtureTransport.shared.hold(earlier, endpoint: "disks")
                let state = PaletteSearchState()
                let old = Task { await state.loadDisks(client: originalClient) }
                await gate.waitUntilHeld()
                await state.loadDisks(client: newClient)
                await gate.release()
                await old.value

                XCTAssertTrue(state.disks?.owner === newClient)
                XCTAssertEqual(state.disks?.rows.first?.scanIdentity, replacement)
            }
        }
    }

    func testConnectionsRetiresDiskActionsWhileHiddenOrWhileAMountReadIsPending() async throws {
        try await withClient { client, token in
            let state = ConnectionDisksState()
            let store = EbbStore()
            store.connection = .ready(client)
            await respond(token, identity: original)
            await state.load(from: client, visible: true)
            let earlier = try XCTUnwrap(state.ready(for: client))
            let disk = try XCTUnwrap(earlier.shortcuts.rows.first)

            state.invalidate()
            await state.load(from: client, visible: false)
            await state.activate(disk, readingID: earlier.id, in: store)
            let hiddenRequests = await ReviewFixtureTransport.shared.requests(token)
            XCTAssertEqual(hiddenRequests.map(\.path), ["/api/v1/storage/disks"])
            XCTAssertEqual(state.phase.displayed?.rows.first?.scanIdentity, original)
            XCTAssertTrue(state.phase.isReading)
            XCTAssertNil(state.ready(for: client))

            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "disks")
            let pending = Task { await state.load(from: client, visible: true) }
            defer { Task { await gate.release() } }
            await gate.waitUntilHeld()
            state.invalidate()
            await respond(token, identity: replacement)
            await state.load(from: client, visible: true)
            let fresh = try XCTUnwrap(state.ready(for: client))
            XCTAssertEqual(fresh.shortcuts.rows.first?.scanIdentity, replacement)

            await respond(token, identity: original)
            await gate.release()
            await pending.value
            await state.activate(disk, readingID: earlier.id, in: store)
            await state.activate(disk, readingID: fresh.id, in: store)
            XCTAssertEqual(state.ready(for: client)?.id, fresh.id)
            XCTAssertEqual(state.ready(for: client)?.shortcuts.rows.first?.scanIdentity, replacement)
            let writes = await ReviewFixtureTransport.shared.writes(token)
            XCTAssertTrue(writes.isEmpty)
            XCTAssertFalse(store.showStoragePicker)
        }
    }

    func testConnectionsKeepsEarlierRowsWhenRefreshFailsAndRetriesWhenVisible() async throws {
        try await withClient { client, token in
            let state = ConnectionDisksState()
            await respond(token, identity: original)
            await state.load(from: client, visible: true)
            state.invalidate()
            await ReviewFixtureTransport.shared.respondWith(token, path: "/storage/disks", status: 503, data: Data())
            await state.load(from: client, visible: true)
            XCTAssertTrue(state.phase.didFail)
            XCTAssertEqual(state.phase.displayed?.rows.first?.scanIdentity, original)
            XCTAssertNil(state.ready(for: client))

            await respond(token, identity: replacement)
            await state.load(from: client, visible: true)
            XCTAssertEqual(state.ready(for: client)?.shortcuts.rows.first?.scanIdentity, replacement)
        }
    }

    private func respond(_ token: String, identity: String, network: Bool = false, endpoint: String = "/storage/disks") async {
        let data = Data("""
            [{"name":"Archive","path":"\(path)","capacity":1024,"free":512,"boot":false,
            "readOnly":false,"network":\(network),"fs":"APFS","scanIdentity":"\(identity)"}]
            """.utf8)
        await ReviewFixtureTransport.shared.respondWith(token, path: endpoint, data: data)
    }

    private func withClient(_ body: (EbbClient, String) async throws -> Void) async throws {
        let token = "disk-shortcuts-" + UUID().uuidString
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let client = try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: token, session: session)
        await ReviewFixtureTransport.shared.register(token, reviews: [])
        do { try await body(client, token) }
        catch { await ReviewFixtureTransport.shared.unregister(token); throw error }
        await ReviewFixtureTransport.shared.unregister(token)
    }
}
