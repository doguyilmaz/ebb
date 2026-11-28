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

    func testSyncedFolderHandoffRequiresAnAdmittedConnectionAndKeepsItsOwner() async throws {
        let (original, originalSession) = try client("original-picker")
        let (replacement, replacementSession) = try client("replacement-picker")
        defer { originalSession.invalidateAndCancel(); replacementSession.invalidateAndCancel() }
        let store = EbbStore()
        store.connection = .ready(original)
        store.showStoragePicker = true
        store.requestSyncedFolderChoice(using: original)
        XCTAssertNil(store.pendingStorageAction)
        XCTAssertTrue(store.showStoragePicker)

        store.engineCapabilities = ["bound-scan-root-v1", "settings-compare-v1", "protected-scan-settings-v1"]
        store.requestSyncedFolderChoice(using: original)
        guard case .chooseSyncedFolder(let owner) = store.pendingStorageAction else {
            return XCTFail("A supported synced-folder action must survive dismissal")
        }
        XCTAssertTrue(owner === original)
        XCTAssertFalse(store.showStoragePicker)

        store.connection = .ready(replacement)
        store.finishStoragePickerDismissal()
        XCTAssertNil(store.pendingStorageAction)
        await store.stop()
    }

    private func client(_ token: String) throws -> (EbbClient, URLSession) {
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: config)
        return (try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: token, session: session), session)
    }

    func testFolderSelectionCapturesOnlyTheListedIdentityAndDoesNotReadTheCatalogAgain() async throws {
        let token = "ebb.storage.\(UUID())"
        await ReviewFixtureTransport.shared.register(token, reviews: [])
        await ReviewFixtureTransport.shared.respondWith(token, path: "/storage/locations", data: try StoragePickerFixture.data())
        let (client, session) = try client(token); defer { session.invalidateAndCancel() }
        let state = StoragePickerState()
        await state.load(client: client)
        let folder = try XCTUnwrap(state.phase.sources.last)
        state.selectedID = folder.id
        await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/selection", data: try JSONSerialization.data(withJSONObject: ["readable": true, "path": folder.path, "identity": "mac1:1:2:0:fixture", "objectIdentity": folder.objectIdentity!]))
        await state.inspectSelection(client: client)
        XCTAssertEqual(state.preparedSelection(client: client)?.path, folder.path)
        XCTAssertNil(state.preparedSelection(client: nil))
        let displayed = state.phase
        await ReviewFixtureTransport.shared.respondWith(token, path: "/storage/locations", status: 503, data: Data(#"{"error":"Unrelated listed location failed"}"#.utf8))
        await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/selection", status: 409, data: Data(#"{"code":"scan-location-changed","error":"Folder replaced"}"#.utf8))
        await state.inspectSelection(client: client)
        let rejected = state.preparedSelection(client: client)
        XCTAssertNil(rejected); XCTAssertNil(state.selectedID); XCTAssertNotNil(state.actionMessage); XCTAssertFalse(state.checking)
        XCTAssertEqual(state.phase, displayed)
        let requests = await ReviewFixtureTransport.shared.requests(token)
        XCTAssertEqual(requests.filter { $0.method == "GET" }.count, 1)
        let captures = requests.filter { $0.method == "POST" }
        XCTAssertEqual(captures.count, 2)
        for (index, capture) in captures.enumerated() {
            let body = try XCTUnwrap(try JSONSerialization.jsonObject(with: capture.body) as? [String: Any])
            XCTAssertEqual(body["path"] as? String, folder.path)
            XCTAssertEqual(body["expectedObjectIdentity"] as? String, folder.objectIdentity)
            XCTAssertEqual(body["reportLocationReason"] as? Bool, true)
            XCTAssertEqual(body["requireReadable"] as? Bool, true)
            XCTAssertEqual(body["expectedRootIdentity"] as? String, index == 0 ? nil : "mac1:1:2:0:fixture")
            XCTAssertEqual(body.count, index == 0 ? 4 : 5)
        }
        let writes = await ReviewFixtureTransport.shared.writes(token)
        XCTAssertEqual(writes, ["selection", "selection"])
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
            await state.inspectSelection(client: client)
            let path = state.preparedSelection(client: client)
            let readsAfter = await ReviewFixtureTransport.shared.reads(token)
            XCTAssertNil(path); XCTAssertEqual(readsBefore, readsAfter)
        }
        await ReviewFixtureTransport.shared.unregister(token)
    }

    func testActivationRetiresProviderChecksAndRequiresAChoiceAfterReplacement() async throws {
        let token = "ebb.storage-active.\(UUID())"
        let transport = ReviewFixtureTransport.shared
        await transport.register(token, reviews: [])
        await transport.respondWith(token, path: "/storage/locations", data: try StoragePickerFixture.data())
        let (client, session) = try client(token)
        defer { session.invalidateAndCancel() }
        let state = StoragePickerState()
        await state.load(client: client)
        XCTAssertFalse(state.retireChecksAfterActivation(client: client), "An unused chooser has no source to revalidate")
        state.selectedID = state.phase.sources.first?.id
        XCTAssertFalse(state.retireChecksAfterActivation(client: client), "The listed boot disk needs no extra activation read")

        let folder = try XCTUnwrap(state.phase.sources.last)
        state.selectedID = folder.id
        let selection = try JSONSerialization.data(withJSONObject: [
            "readable": true, "path": folder.path, "identity": "mac1:1:2:0:fixture", "objectIdentity": try XCTUnwrap(folder.objectIdentity)
        ])
        await transport.respondWith(token, method: "POST", path: "/storage/selection", data: selection)
        await state.inspectSelection(client: client)
        let attempt = try XCTUnwrap(state.scanAttempt(client: client))
        XCTAssertTrue(state.retireChecksAfterActivation(client: client))
        XCTAssertTrue(state.refreshing)
        XCTAssertNil(state.preparedSelection(client: client))
        let retired = await state.confirmSelection(attempt)
        XCTAssertNil(retired)
        await state.load(client: client)
        await state.inspectSelection(client: client)
        XCTAssertEqual(state.prepared, attempt.selection, "The same provider folder can be used after a fresh observation")

        let gate = await transport.hold(token, endpoint: "selection")
        let current = try XCTUnwrap(state.scanAttempt(client: client))
        let confirmation = Task { await state.confirmSelection(current) }
        await gate.waitUntilHeld()
        XCTAssertTrue(state.retireChecksAfterActivation(client: client))
        await transport.respondWith(token, path: "/storage/locations", data: try StoragePickerFixture.data(identity: "new-object"))
        await state.load(client: client)
        await gate.release()
        let late = await confirmation.value
        XCTAssertNil(late)
        XCTAssertNil(state.selectedID)
        XCTAssertNil(state.preparedSelection(client: client))
        XCTAssertEqual(state.actionMessage, "This location changed. Select it again after checking the details.")
        let requests = await transport.requests(token)
        XCTAssertEqual(requests.filter { $0.path == "/api/v1/storage/locations" }.count, 3)
        XCTAssertTrue(requests.allSatisfy { $0.path.hasSuffix("/storage/locations") || $0.path.hasSuffix("/storage/selection") })
        await transport.unregister(token)
    }

    func testActivationKeepsTheFullSelectedIdentityEvenWhenTheCatalogObjectStillMatches() async throws {
        let token = "ebb.storage-binding-active.\(UUID())"
        let transport = ReviewFixtureTransport.shared
        await transport.register(token, reviews: [])
        await transport.respondWith(token, path: "/storage/locations", data: try StoragePickerFixture.data())
        let (client, session) = try client(token)
        defer { session.invalidateAndCancel() }
        let state = StoragePickerState()
        await state.load(client: client)
        let folder = try XCTUnwrap(state.phase.sources.last)
        let object = try XCTUnwrap(folder.objectIdentity)
        func selection(_ identity: String) throws -> Data {
            try JSONSerialization.data(withJSONObject: ["readable": true, "path": folder.path, "identity": identity, "objectIdentity": object])
        }
        state.selectedID = folder.id
        let original = "mac1:1:2:0:original-volume"
        await transport.respondWith(token, method: "POST", path: "/storage/selection", data: try selection(original))
        await state.inspectSelection(client: client)
        XCTAssertEqual(state.prepared?.identity, original)
        XCTAssertTrue(state.retireChecksAfterActivation(client: client))
        await state.load(client: client)
        XCTAssertEqual(state.selected, folder)
        await transport.respondWith(token, method: "POST", path: "/storage/selection", data: try selection("mac1:1:2:0:replacement-volume"))
        await state.inspectSelection(client: client)
        XCTAssertNil(state.selectedID)
        XCTAssertNil(state.prepared)
        let requests = await transport.requests(token)
        let finalRead = try XCTUnwrap(requests.last)
        let body = try XCTUnwrap(try JSONSerialization.jsonObject(with: finalRead.body) as? [String: Any])
        XCTAssertEqual(body["expectedRootIdentity"] as? String, original)
        XCTAssertEqual(body["expectedObjectIdentity"] as? String, object)
        await transport.unregister(token)
    }

    func testScanConfirmationUsesThePreparedRootAndRejectsAnUnexpectedReplacement() async throws {
        let token = "ebb.storage-confirm.\(UUID())"
        let transport = ReviewFixtureTransport.shared
        await transport.register(token, reviews: [])
        await transport.respondWith(token, path: "/storage/locations", data: try StoragePickerFixture.data())
        let (client, session) = try client(token)
        defer { session.invalidateAndCancel() }
        let state = StoragePickerState()
        await state.load(client: client)
        let folder = try XCTUnwrap(state.phase.sources.last)
        state.selectedID = folder.id
        let identity = "mac1:1:2:0:original"
        let object = try XCTUnwrap(folder.objectIdentity)
        let original = try JSONSerialization.data(withJSONObject: [
            "readable": true, "path": folder.path, "identity": identity, "objectIdentity": object
        ])
        await transport.respondWith(token, method: "POST", path: "/storage/selection", data: original)
        await state.inspectSelection(client: client)
        let choice = try XCTUnwrap(state.preparedSelection(client: client))
        let retired = try XCTUnwrap(state.scanAttempt(client: client))
        state.selectedID = nil
        state.selectedID = folder.id
        await state.inspectSelection(client: client)
        let stale = await state.confirmSelection(retired)
        XCTAssertNil(stale)
        XCTAssertEqual(state.preparedSelection(client: client), choice)
        let attempt = try XCTUnwrap(state.scanAttempt(client: client))
        let confirmed = await state.confirmSelection(attempt)
        XCTAssertEqual(confirmed, choice)

        let replacement = try JSONSerialization.data(withJSONObject: [
            "readable": true, "path": folder.path, "identity": "mac1:1:3:0:replacement", "objectIdentity": object
        ])
        await transport.respondWith(token, method: "POST", path: "/storage/selection", data: replacement)
        let current = try XCTUnwrap(state.scanAttempt(client: client))
        let refused = await state.confirmSelection(current)
        XCTAssertNil(refused)
        XCTAssertNil(state.preparedSelection(client: client))
        XCTAssertNil(state.selectedID)
        XCTAssertEqual(state.phase.sources.last, folder)
        XCTAssertEqual(state.actionMessage, "This location changed. Refresh and choose it again.")

        let requests = await transport.requests(token)
        let captures = requests.filter { $0.method == "POST" && $0.path == "/api/v1/storage/selection" }
        XCTAssertEqual(captures.count, 4)
        for capture in captures.suffix(2) {
            let body = try XCTUnwrap(try JSONSerialization.jsonObject(with: capture.body) as? [String: Any])
            XCTAssertEqual(body["path"] as? String, folder.path)
            XCTAssertEqual(body["expectedRootIdentity"] as? String, identity)
            XCTAssertEqual(body["expectedObjectIdentity"] as? String, object)
            XCTAssertEqual(body["reportLocationReason"] as? Bool, true)
        }
        let writes = await transport.writes(token)
        XCTAssertEqual(writes, ["selection", "selection", "selection", "selection"])
        await transport.unregister(token)
    }

    func testHeldScanConfirmationCannotOutliveSelectionConnectionOrPresentation() async throws {
        for change in ["choose another", "connection", "eject", "dismiss"] {
            let token = "ebb.storage-confirm-held.\(UUID())"
            let transport = ReviewFixtureTransport.shared
            await transport.register(token, reviews: [])
            await transport.respondWith(token, path: "/storage/locations", data: try StoragePickerFixture.data())
            let (client, session) = try client(token)
            defer { session.invalidateAndCancel() }
            let state = StoragePickerState()
            await state.load(client: client)
            let optionalDisk = state.phase.sources.first { $0.path == "/Volumes/Studio Archive" }
            let disk = try XCTUnwrap(optionalDisk)
            state.selectedID = disk.id
            let identity = try XCTUnwrap(disk.rootIdentity)
            let observed = try JSONSerialization.data(withJSONObject: ["readable": true, "path": disk.path, "identity": identity])
            await transport.respondWith(token, method: "POST", path: "/storage/selection", data: observed)
            await state.inspectSelection(client: client)
            XCTAssertNotNil(state.preparedSelection(client: client))
            let gate = await transport.hold(token, endpoint: "selection")
            let selected = try XCTUnwrap(state.scanAttempt(client: client))
            let attempt = Task { await state.confirmSelection(selected) }
            await gate.waitUntilHeld()
            XCTAssertTrue(state.checking)
            XCTAssertNil(state.preparedSelection(client: client))
            switch change {
            case "choose another": state.selectedID = state.phase.sources.last?.id
            case "connection": await state.load(client: nil)
            case "eject": state.volumeUnmounted(at: disk.path)
            default: state.invalidate()
            }
            await gate.release()
            let result = await attempt.value
            XCTAssertNil(result, change)
            XCTAssertNil(state.preparedSelection(client: client), change)
            XCTAssertFalse(state.checking, change)
            await transport.unregister(token)
        }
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
        let selectionGate = await ReviewFixtureTransport.shared.hold(newToken, endpoint: "selection")
        let selection = Task { await state.inspectSelection(client: new) }
        await selectionGate.waitUntilHeld()
        state.invalidate()
        await selectionGate.release()
        await selection.value
        let result = state.preparedSelection(client: new)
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

    func testFailedRefreshRetainsRowsButRequiresFreshCatalogAndCapture() async throws {
        let token = "ebb.storage-refresh-failure.\(UUID())"
        await ReviewFixtureTransport.shared.register(token, reviews: [])
        let catalog = try StoragePickerFixture.data()
        await ReviewFixtureTransport.shared.respondWith(token, path: "/storage/locations", data: catalog)
        let (client, session) = try client(token); defer { session.invalidateAndCancel() }
        let state = StoragePickerState()
        await state.load(client: client)
        let folder = try XCTUnwrap(state.phase.sources.last)
        state.selectedID = folder.id
        let captured = try JSONSerialization.data(withJSONObject: ["readable": true, "path": folder.path, "identity": "owned", "objectIdentity": folder.objectIdentity!])
        await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/selection", data: captured)
        await state.inspectSelection(client: client)
        XCTAssertNotNil(state.preparedSelection(client: client))

        let rows = state.phase.sources
        await ReviewFixtureTransport.shared.respondWith(token, path: "/storage/locations", status: 503, data: Data(#"{"error":"Refresh temporarily unavailable"}"#.utf8))
        await state.load(client: client)
        guard case .retained(_, let error) = state.phase else { return XCTFail("Expected the previous list") }
        XCTAssertTrue(error.contains("Refresh temporarily unavailable"))
        XCTAssertEqual(state.phase.sources, rows)
        XCTAssertEqual(state.selected, folder)
        XCTAssertNil(state.preparedSelection(client: client))
        await state.inspectSelection(client: client)
        let attempts = await ReviewFixtureTransport.shared.writes(token)
        XCTAssertEqual(attempts, ["selection"])

        await ReviewFixtureTransport.shared.respondWith(token, path: "/storage/locations", data: catalog)
        await state.load(client: client)
        XCTAssertEqual(state.selected, folder)
        XCTAssertNil(state.preparedSelection(client: client))
        await state.inspectSelection(client: client)
        XCTAssertEqual(state.preparedSelection(client: client)?.identity, "owned")
        await ReviewFixtureTransport.shared.unregister(token)
    }
    func testFailedCaptureNeverReusesAnEarlierPreparedIdentityOrDowngrades() async throws {
        let token = "ebb.storage-capture.\(UUID())"
        await ReviewFixtureTransport.shared.register(token, reviews: [])
        await ReviewFixtureTransport.shared.respondWith(token, path: "/storage/locations", data: try StoragePickerFixture.data())
        let (client, session) = try client(token); defer { session.invalidateAndCancel() }
        let state = StoragePickerState(); await state.load(client: client)
        state.selectedID = state.phase.sources.last?.id
        let folder = try XCTUnwrap(state.selected)
        for status in [404, 405, 503, 200, 409] {
            await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/selection", data: try JSONSerialization.data(withJSONObject: ["readable": true, "path": folder.path, "identity": "original", "objectIdentity": folder.objectIdentity!]))
            await state.inspectSelection(client: client)
            XCTAssertNotNil(state.preparedSelection(client: client))
            let response = status == 200 ? ["path": "/wrong", "identity": "other"] : ["error": "Fixture rejection", "code": status == 409 ? "scan-location-changed" : "unavailable"]
            await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/selection", status: status, data: try JSONSerialization.data(withJSONObject: response))
            await state.inspectSelection(client: client)
            XCTAssertNil(state.preparedSelection(client: client)); XCTAssertNotNil(state.actionMessage)
        }
        XCTAssertNil(state.selectedID)
        let writes = await ReviewFixtureTransport.shared.writes(token)
        XCTAssertTrue(writes.allSatisfy { $0 == "selection" })
        await ReviewFixtureTransport.shared.unregister(token)
    }

    func testChangingChoiceOrConnectionRetiresHeldCapture() async throws {
        for retire in ["choice", "connection", "dismiss", "cancel"] {
            let token = "ebb.storage-held.\(UUID())"
            await ReviewFixtureTransport.shared.register(token, reviews: [])
            await ReviewFixtureTransport.shared.respondWith(token, path: "/storage/locations", data: try StoragePickerFixture.data())
            let (client, session) = try client(token); defer { session.invalidateAndCancel() }
            let state = StoragePickerState(); await state.load(client: client)
            state.selectedID = state.phase.sources.last?.id
            let path = try XCTUnwrap(state.selected?.path)
            await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/selection", data: try JSONSerialization.data(withJSONObject: ["readable": true, "path": path, "identity": "old"]))
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "selection")
            let pending = Task { await state.inspectSelection(client: client) }
            await gate.waitUntilHeld()
            XCTAssertTrue(state.checking); XCTAssertNil(state.preparedSelection(client: client))
            switch retire {
            case "choice": state.selectedID = state.phase.sources.first?.id
            case "connection": await state.load(client: nil)
            case "dismiss": state.invalidate()
            default: pending.cancel()
            }
            await gate.release(); await pending.value
            XCTAssertNil(state.preparedSelection(client: client)); XCTAssertFalse(state.checking)
            await ReviewFixtureTransport.shared.unregister(token)
        }
    }

    func testOlderCaptureServiceCannotSilentlyIgnoreCatalogIdentity() async throws {
        let token = "ebb.storage-old-contract.\(UUID())"
        await ReviewFixtureTransport.shared.register(token, reviews: [])
        await ReviewFixtureTransport.shared.respondWith(token, path: "/storage/locations", data: try StoragePickerFixture.data())
        let (client, session) = try client(token); defer { session.invalidateAndCancel() }
        let state = StoragePickerState(); await state.load(client: client)
        state.selectedID = state.phase.sources.last?.id
        let folder = try XCTUnwrap(state.selected)
        for observation in [nil, "replacement"] as [String?] {
            var body: [String: Any] = ["path": folder.path, "identity": "otherwise-valid-root", "readable": true]
            body["objectIdentity"] = observation
            await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/selection", data: try JSONSerialization.data(withJSONObject: body))
            await state.inspectSelection(client: client)
            XCTAssertNil(state.preparedSelection(client: client)); XCTAssertNotNil(state.actionMessage)
        }
        let writes = await ReviewFixtureTransport.shared.writes(token)
        XCTAssertEqual(writes, ["selection", "selection"])
        await ReviewFixtureTransport.shared.unregister(token)
    }

    func testScanConfirmationRequiresACurrentReadProofEvenForTheSameFolder() async throws {
        let token = "ebb.storage-read-proof.\(UUID())"
        let transport = ReviewFixtureTransport.shared
        await transport.register(token, reviews: [])
        let (client, session) = try client(token)
        addTeardownBlock { session.invalidateAndCancel(); await transport.unregister(token) }
        await transport.respondWith(token, path: "/storage/locations", data: try StoragePickerFixture.data())
        let state = StoragePickerState()
        await state.load(client: client)
        let folder = try XCTUnwrap(state.phase.sources.last)
        state.selectedID = folder.id
        let observation = try XCTUnwrap(folder.objectIdentity)
        var reply: [String: Any] = ["path": folder.path, "identity": "mac1:1:2:0:fixture", "objectIdentity": observation]
        for readable in [nil, false] as [Bool?] {
            reply["readable"] = readable
            await transport.respondWith(token, method: "POST", path: "/storage/selection",
                data: try JSONSerialization.data(withJSONObject: reply))
            await state.inspectSelection(client: client)
            XCTAssertNil(state.scanAttempt(client: client))
            XCTAssertEqual(state.selectedID, folder.id)
        }
        reply["readable"] = true
        await transport.respondWith(token, method: "POST", path: "/storage/selection",
            data: try JSONSerialization.data(withJSONObject: reply))
        await state.inspectSelection(client: client)
        let attempt = try XCTUnwrap(state.scanAttempt(client: client))
        reply["readable"] = nil
        await transport.respondWith(token, method: "POST", path: "/storage/selection",
            data: try JSONSerialization.data(withJSONObject: reply))
        let confirmed = await state.confirmSelection(attempt)
        XCTAssertNil(confirmed)
        XCTAssertNil(state.scanAttempt(client: client))
        XCTAssertTrue(state.actionMessage?.contains("confirm read access") == true)
        XCTAssertEqual(state.selectedID, folder.id)
    }

    func testUnavailableFolderKeepsItsSelectionUntilARefreshAndFreshCapture() async throws {
        let token = "ebb.storage-offline-folder.\(UUID())"
        let transport = ReviewFixtureTransport.shared
        await transport.register(token, reviews: [])
        let (client, session) = try client(token); defer { session.invalidateAndCancel() }
        let catalog = try StoragePickerFixture.data(cleanupProtected: true)
        await transport.respondWith(token, path: "/storage/locations", data: catalog)
        let state = StoragePickerState()
        await state.load(client: client)
        let folder = try XCTUnwrap(state.phase.sources.last)
        state.selectedID = folder.id
        let captured = try JSONSerialization.data(withJSONObject: ["readable": true, "path": folder.path, "identity": "fixture",
            "objectIdentity": try XCTUnwrap(folder.objectIdentity)])
        await transport.respondWith(token, method: "POST", path: "/storage/selection", data: captured)
        await state.inspectSelection(client: client)
        XCTAssertNotNil(state.preparedSelection(client: client))
        await transport.respondWith(token, method: "POST", path: "/storage/selection", status: 409,
            data: Data(#"{"code":"scan-location-unavailable","error":"Fixture provider is offline"}"#.utf8))
        await state.inspectSelection(client: client)
        XCTAssertEqual(state.selected, folder)
        XCTAssertEqual(state.unavailableLocations[folder.id], .unavailable)
        XCTAssertNil(state.preparedSelection(client: client))

        await transport.respondWith(token, method: "POST", path: "/storage/selection", data: captured)
        await state.inspectSelection(client: client)
        XCTAssertNil(state.preparedSelection(client: client), "The old catalog cannot authorize another capture")
        await transport.respondWith(token, path: "/storage/locations", status: 503, data: Data(#"{"error":"Refresh failed"}"#.utf8))
        await state.load(client: client)
        await state.inspectSelection(client: client)
        XCTAssertEqual(state.selected, folder)
        XCTAssertEqual(state.unavailableLocations[folder.id], .unavailable)
        XCTAssertNil(state.preparedSelection(client: client))
        let attempts = await transport.writes(token)
        XCTAssertEqual(attempts, ["selection", "selection"])

        await transport.respondWith(token, path: "/storage/locations", data: catalog)
        await state.load(client: client)
        XCTAssertEqual(state.selected, folder)
        XCTAssertTrue(state.unavailableLocations.isEmpty)
        XCTAssertNil(state.preparedSelection(client: client), "A catalog response cannot authorize a scan")
        await state.inspectSelection(client: client)
        XCTAssertEqual(state.preparedSelection(client: client)?.identity, "fixture")
        await transport.unregister(token)
    }

    func testOnlineOnlyCaptureShowsDownloadAdviceAndRequiresFreshVerification() async throws {
        let token = "ebb.storage-online-folder.\(UUID())"
        let transport = ReviewFixtureTransport.shared
        await transport.register(token, reviews: [])
        let (client, session) = try client(token); defer { session.invalidateAndCancel() }
        let catalog = try StoragePickerFixture.data(cleanupProtected: true)
        await transport.respondWith(token, path: "/storage/locations", data: catalog)
        let state = StoragePickerState()
        await state.load(client: client)
        let folder = try XCTUnwrap(state.phase.sources.last)
        state.selectedID = folder.id
        await transport.respondWith(token, method: "POST", path: "/storage/selection", status: 409,
            data: Data(#"{"code":"scan-location-online-only","error":"became a placeholder"}"#.utf8))
        await state.inspectSelection(client: client)
        XCTAssertEqual(state.selected, folder)
        XCTAssertEqual(state.unavailableLocations[folder.id], .diagnosed(.onlineOnly))
        XCTAssertNil(state.preparedSelection(client: client))
        await state.inspectSelection(client: client)
        let attempts = await transport.writes(token)
        XCTAssertEqual(attempts, ["selection"])
        await state.load(client: client)
        XCTAssertNil(state.actionMessage)
        XCTAssertNil(state.preparedSelection(client: client))
        await transport.unregister(token)
    }

    func testCloudFolderKeepsItsDetailsWhileAccessIsDeniedAndRechecksTheOriginalBinding() async throws {
        let token = "ebb.storage-access.\(UUID())"
        let transport = ReviewFixtureTransport.shared
        await transport.register(token, reviews: [])
        let (client, session) = try client(token)
        addTeardownBlock { session.invalidateAndCancel(); await transport.unregister(token) }
        let catalog = try StoragePickerFixture.data(count: 1, cleanupProtected: true)
        let denied = try StoragePickerFixture.data(state: "unverified", count: 1, cleanupProtected: true,
                                                   reason: "permission-required")
        await transport.respondWith(token, path: "/storage/locations", data: catalog)
        let state = StoragePickerState()
        await state.load(client: client)
        let folder = try XCTUnwrap(state.phase.sources.last)
        let observation = try XCTUnwrap(folder.objectIdentity)
        state.selectedID = folder.id
        let identity = "mac1:1:2:0:original"
        let captured = try JSONSerialization.data(withJSONObject: [
            "readable": true, "path": folder.path, "identity": identity, "objectIdentity": observation
        ])
        await transport.respondWith(token, method: "POST", path: "/storage/selection", data: captured)
        await state.inspectSelection(client: client)
        XCTAssertEqual(state.prepared?.identity, identity)

        await transport.respondWith(token, path: "/storage/locations", data: denied)
        await state.load(client: client)
        await state.inspectSelection(client: client)
        XCTAssertEqual(state.selectedID, folder.id)
        XCTAssertEqual(state.selected?.summary, "Access needed")
        XCTAssertEqual(state.selected?.canScan, false)
        XCTAssertNil(state.scanAttempt(client: client))
        let deniedAttempts = await transport.writes(token)
        XCTAssertEqual(deniedAttempts, ["selection"])

        await transport.respondWith(token, path: "/storage/locations", data: catalog)
        await state.load(client: client)
        XCTAssertEqual(state.selectedID, folder.id)
        XCTAssertNil(state.prepared, "The catalog alone cannot restore scan admission")
        await state.inspectSelection(client: client)
        XCTAssertEqual(state.prepared?.identity, identity)
        let requests = await transport.requests(token)
        let recheck = try XCTUnwrap(requests.last)
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: recheck.body) as? [String: Any])
        XCTAssertEqual(body["expectedRootIdentity"] as? String, identity)
        XCTAssertEqual(body["expectedObjectIdentity"] as? String, observation)
        XCTAssertEqual(body["requireReadable"] as? Bool, true)

        await transport.respondWith(token, path: "/storage/locations", data: denied)
        await state.load(client: client)
        await transport.respondWith(token, path: "/storage/locations",
            data: try StoragePickerFixture.data(identity: "9:9", count: 1, cleanupProtected: true))
        await state.load(client: client)
        XCTAssertNil(state.selectedID, "A new directory at the earlier path needs an explicit choice")
        XCTAssertNil(state.scanAttempt(client: client))
    }

    func testPreviouslyVerifiedCloudFolderKeepsItsPathAndBindingWhileMissing() async throws {
        let token = "ebb.storage-missing-folder.\(UUID())"
        let transport = ReviewFixtureTransport.shared
        await transport.register(token, reviews: [])
        let (client, session) = try client(token)
        addTeardownBlock { session.invalidateAndCancel(); await transport.unregister(token) }
        let catalog = try StoragePickerFixture.data(count: 1, cleanupProtected: true)
        let absent = try StoragePickerFixture.data(count: 0)
        await transport.respondWith(token, path: "/storage/locations", data: catalog)
        let state = StoragePickerState()
        await state.load(client: client)
        let folder = try XCTUnwrap(state.phase.sources.last)
        let object = try XCTUnwrap(folder.objectIdentity)
        let root = "mac1:1:2:0:owned-root"
        let oldCapture = try JSONSerialization.data(withJSONObject: ["readable": true, "path": folder.path, "identity": root, "objectIdentity": object])
        await transport.respondWith(token, method: "POST", path: "/storage/selection", data: oldCapture)
        state.selectedID = folder.id
        await state.inspectSelection(client: client)
        let oldAttempt = try XCTUnwrap(state.scanAttempt(client: client))

        await transport.respondWith(token, path: "/storage/locations", data: absent)
        for _ in 0..<2 {
            await state.load(client: client)
            XCTAssertEqual(state.missingSelection, folder)
            XCTAssertEqual(state.selected, folder)
            XCTAssertFalse(state.phase.sources.contains(folder))
            XCTAssertNil(state.scanAttempt(client: client))
            await state.inspectSelection(client: client)
            let earlier = await state.confirmSelection(oldAttempt)
            XCTAssertNil(earlier)
        }
        let offlineRequests = await transport.writes(token)
        XCTAssertEqual(offlineRequests, ["selection"])

        await transport.respondWith(token, path: "/storage/locations", data: catalog)
        await state.load(client: client)
        XCTAssertNil(state.missingSelection)
        XCTAssertNil(state.scanAttempt(client: client))
        await state.inspectSelection(client: client)
        XCTAssertEqual(state.scanAttempt(client: client)?.selection.identity, root)
        let onlineRequests = await transport.requests(token)
        let check = try XCTUnwrap(onlineRequests.last)
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: check.body) as? [String: Any])
        XCTAssertEqual(body["expectedRootIdentity"] as? String, root)
        XCTAssertEqual(body["expectedObjectIdentity"] as? String, object)

        await transport.respondWith(token, path: "/storage/locations", data: absent)
        await state.load(client: client)
        await transport.respondWith(token, path: "/storage/locations",
            data: try StoragePickerFixture.data(identity: "9:9", count: 1, cleanupProtected: true))
        await state.load(client: client)
        await state.inspectSelection(client: client)
        XCTAssertNil(state.selectedID)
        XCTAssertNil(state.missingSelection)
        XCTAssertNil(state.scanAttempt(client: client))
        XCTAssertTrue(state.actionMessage?.contains("changed") == true)
        let requestsAfterReplacement = await transport.writes(token)
        XCTAssertEqual(requestsAfterReplacement, ["selection", "selection"])
    }

    func testVerifiedEjectedDiskKeepsItsPathWithoutGrantingAReplacementScan() async throws {
        let token = "ebb.storage-missing-disk.\(UUID())"
        let transport = ReviewFixtureTransport.shared
        await transport.register(token, reviews: [])
        let (client, session) = try client(token)
        addTeardownBlock { session.invalidateAndCancel(); await transport.unregister(token) }
        await transport.respondWith(token, path: "/storage/locations", data: try StoragePickerFixture.data())
        let state = StoragePickerState()
        await state.load(client: client)
        let disk = try XCTUnwrap(state.phase.sources.first { $0.path == "/Volumes/Studio Archive" })
        let root = try XCTUnwrap(disk.rootIdentity)
        await transport.respondWith(token, method: "POST", path: "/storage/selection",
            data: try JSONSerialization.data(withJSONObject: ["readable": true, "path": disk.path, "identity": root]))
        state.selectedID = disk.id
        await state.inspectSelection(client: client)
        XCTAssertEqual(state.scanAttempt(client: client)?.selection.identity, root)

        state.volumeUnmounted(at: disk.path)
        await transport.respondWith(token, path: "/storage/locations",
            data: try StoragePickerFixture.data(includeExternalDisk: false))
        await state.load(client: client)
        XCTAssertEqual(state.missingSelection, disk)
        XCTAssertNil(state.scanAttempt(client: client))
        XCTAssertTrue(state.volumeMounted(at: disk.path))
        await transport.respondWith(token, path: "/storage/locations",
            data: try StoragePickerFixture.data(diskIdentity: "mac1:1:2:0:replacement"))
        await state.load(client: client)
        await state.inspectSelection(client: client)
        XCTAssertNil(state.selectedID)
        XCTAssertNil(state.scanAttempt(client: client))
        let writes = await transport.writes(token)
        XCTAssertEqual(writes, ["selection"])
    }

    func testAbsentEjectedVolumeStillRefreshesOnMountAndNeedsAnExplicitNewChoice() async throws {
        let token = "ebb.storage-absent-volume.\(UUID())"
        let transport = ReviewFixtureTransport.shared
        await transport.register(token, reviews: [])
        let (client, session) = try client(token); defer { session.invalidateAndCancel() }
        let mount = "/Volumes/Studio Archive"
        await transport.respondWith(token, path: "/storage/locations", data: try StoragePickerFixture.data())
        let state = StoragePickerState()
        await state.load(client: client)
        state.selectedID = state.phase.sources.first { $0.path == mount }?.id
        state.volumeUnmounted(at: mount)
        await transport.respondWith(token, path: "/storage/locations", data: try StoragePickerFixture.data(count: 0, includeExternalDisk: false))
        await state.load(client: client)
        XCTAssertNil(state.selectedID)
        XCTAssertTrue(state.actionMessage?.contains("no longer listed") == true)
        XCTAssertTrue(state.shouldRefreshAfterMount(at: mount))

        await transport.respondWith(token, path: "/storage/locations", data: try StoragePickerFixture.data(diskIdentity: "mac1:1:2:0:replacement"))
        await state.load(client: client)
        await state.inspectSelection(client: client)
        XCTAssertFalse(state.shouldRefreshAfterMount(at: mount))
        XCTAssertNil(state.selectedID)
        XCTAssertNil(state.preparedSelection(client: client))
        let writes = await transport.writes(token)
        XCTAssertTrue(writes.isEmpty)

        let replacement = try XCTUnwrap(state.phase.sources.first { $0.path == mount })
        let newIdentity = try XCTUnwrap(replacement.rootIdentity)
        await transport.respondWith(token, method: "POST", path: "/storage/selection",
            data: try JSONSerialization.data(withJSONObject: ["readable": true, "path": mount, "identity": newIdentity]))
        state.selectedID = replacement.id
        await state.inspectSelection(client: client)
        XCTAssertEqual(state.preparedSelection(client: client)?.identity, newIdentity)
        await transport.unregister(token)
    }

    func testDiskIntakeMatchesTheListedRootWithoutReadingTheCatalogAgain() async throws {
        let token = "ebb.storage-disk-intake.\(UUID())"
        await ReviewFixtureTransport.shared.register(token, reviews: [])
        let (client, session) = try client(token); defer { session.invalidateAndCancel() }
        let state = StoragePickerState()
        await ReviewFixtureTransport.shared.respondWith(token, path: "/storage/locations", data: try StoragePickerFixture.data())
        await state.load(client: client)
        let disk = try XCTUnwrap(state.phase.sources.first { $0.path == "/Volumes/Studio Archive" })
        let listedIdentity = try XCTUnwrap(disk.rootIdentity)
        state.selectedID = disk.id
        for current in [listedIdentity, "mac1:1:2:0:replacement"] {
            let capture = try JSONSerialization.data(withJSONObject: ["readable": true, "path": disk.path, "identity": current, "objectIdentity": "1:2"])
            await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/storage/selection", data: capture)
            await state.inspectSelection(client: client)
            XCTAssertEqual(state.preparedSelection(client: client)?.identity, current == listedIdentity ? listedIdentity : nil)
        }
        XCTAssertNil(state.selectedID)
        XCTAssertTrue(state.actionMessage?.contains("Refresh") == true)
        let requests = await ReviewFixtureTransport.shared.requests(token)
        XCTAssertEqual(requests.filter { $0.method == "GET" }.count, 1)
        let captures = requests.filter { $0.method == "POST" }
        XCTAssertEqual(captures.count, 2)
        for request in captures {
            let body = try XCTUnwrap(JSONSerialization.jsonObject(with: request.body) as? [String: Any])
            XCTAssertEqual(body["path"] as? String, disk.path)
            XCTAssertEqual(body["expectedRootIdentity"] as? String, listedIdentity)
            XCTAssertEqual(body["reportLocationReason"] as? Bool, true)
            XCTAssertEqual(body["requireReadable"] as? Bool, true)
            XCTAssertEqual(body.count, 4)
        }
        await ReviewFixtureTransport.shared.unregister(token)
    }

    func testDiskWithoutAnIdentityOffersExplicitFolderChoiceWithoutCapturing() async throws {
        let token = "ebb.storage-unverified-disk.\(UUID())"
        await ReviewFixtureTransport.shared.register(token, reviews: [])
        let (client, session) = try client(token); defer { session.invalidateAndCancel() }
        await ReviewFixtureTransport.shared.respondWith(token, path: "/storage/locations", data: try StoragePickerFixture.data(diskIdentity: nil))
        let state = StoragePickerState(); await state.load(client: client)
        let disk = try XCTUnwrap(state.phase.sources.first)
        state.selectedID = disk.id
        XCTAssertFalse(disk.canScan)
        XCTAssertTrue(disk.explanation.contains("Choose folder"))
        await state.inspectSelection(client: client)
        let writes = await ReviewFixtureTransport.shared.writes(token)
        XCTAssertEqual(writes, [])
        XCTAssertNil(state.preparedSelection(client: client))
        await ReviewFixtureTransport.shared.unregister(token)
    }

    func testUnmountKeepsTheRowButRetiresThePreparedDiskAndHeldSubfolder() async throws {
        let token = "ebb.storage-unmount.\(UUID())"
        let transport = ReviewFixtureTransport.shared
        await transport.register(token, reviews: [])
        let mount = "/Volumes/Studio Archive"
        let catalog = try StoragePickerFixture.data(folderRoot: mount + "/Studio provider")
        await transport.respondWith(token, path: "/storage/locations", data: catalog)
        let (client, session) = try client(token); defer { session.invalidateAndCancel() }
        let state = StoragePickerState()
        await state.load(client: client)
        let disk = try XCTUnwrap(state.phase.sources.first { $0.path == mount })
        let diskReply = try JSONSerialization.data(withJSONObject: ["readable": true, "path": disk.path, "identity": try XCTUnwrap(disk.rootIdentity)])
        state.selectedID = disk.id
        await transport.respondWith(token, method: "POST", path: "/storage/selection", data: diskReply)
        await state.inspectSelection(client: client)
        state.volumeUnmounted(at: "/Volumes/Studio")
        XCTAssertNotNil(state.preparedSelection(client: client), "A sibling with a matching path prefix is a different volume")
        state.volumeUnmounted(at: mount)
        XCTAssertEqual(state.selected, disk)
        XCTAssertEqual(state.unmountedVolumes, [mount])
        XCTAssertTrue(state.shouldRefreshAfterMount(at: mount))
        XCTAssertFalse(state.unmountedVolumes.contains("/Volumes/Studio"))
        XCTAssertTrue(state.shouldRefreshAfterMount(at: "/Volumes/Studio"), "A newly mounted sibling changes the catalog as a separate disk")
        XCTAssertFalse(state.shouldRefreshAfterMount(at: "/System/Volumes/Data"))
        XCTAssertNil(state.preparedSelection(client: client))
        await state.inspectSelection(client: client)
        let writesAfterUnmount = await transport.writes(token)
        XCTAssertEqual(writesAfterUnmount, ["selection"])

        await state.load(client: client)
        XCTAssertTrue(state.unmountedVolumes.isEmpty)
        XCTAssertFalse(state.shouldRefreshAfterMount(at: mount))
        XCTAssertNil(state.preparedSelection(client: client), "Refreshing still requires a fresh capture")
        let folder = try XCTUnwrap(state.phase.sources.last)
        state.selectedID = folder.id
        let folderReply = try JSONSerialization.data(withJSONObject: ["readable": true, "path": folder.path,
            "identity": "mac1:1:2:0:folder", "objectIdentity": try XCTUnwrap(folder.objectIdentity)])
        await transport.respondWith(token, method: "POST", path: "/storage/selection", data: folderReply)
        let gate = await transport.hold(token, endpoint: "selection")
        let pending = Task { await state.inspectSelection(client: client) }
        await gate.waitUntilHeld()
        XCTAssertTrue(state.checking)
        state.volumeUnmounted(at: mount)
        XCTAssertFalse(state.checking)
        await gate.release(); await pending.value
        XCTAssertNil(state.preparedSelection(client: client))
        XCTAssertEqual(state.selected, folder)
        await transport.unregister(token)
    }

    func testCatalogReadOverlappingAnUnmountCannotEnableTheOldMount() async throws {
        let token = "ebb.storage-unmount-during-refresh.\(UUID())"
        let transport = ReviewFixtureTransport.shared
        await transport.register(token, reviews: [])
        await transport.respondWith(token, path: "/storage/locations", data: try StoragePickerFixture.data())
        let (client, session) = try client(token); defer { session.invalidateAndCancel() }
        let state = StoragePickerState()
        let mount = "/Volumes/Studio Archive"
        let gate = await transport.hold(token, endpoint: "locations")
        let read = Task { await state.load(client: client) }
        await gate.waitUntilHeld()
        state.volumeUnmounted(at: mount)
        await gate.release(); await read.value

        let old = try XCTUnwrap(state.phase.sources.first { $0.path == mount })
        state.selectedID = old.id
        await state.inspectSelection(client: client)
        XCTAssertEqual(state.unmountedVolumes, [mount])
        XCTAssertNil(state.preparedSelection(client: client))
        let writes = await transport.writes(token)
        XCTAssertTrue(writes.isEmpty)

        await transport.respondWith(token, path: "/storage/locations", data: try StoragePickerFixture.data(diskIdentity: "mac1:1:2:0:replacement"))
        await state.load(client: client)
        XCTAssertNil(state.selectedID)
        XCTAssertTrue(state.unmountedVolumes.isEmpty)
        XCTAssertTrue(state.actionMessage?.contains("changed") == true)
        await transport.unregister(token)
    }

    func testMountAtThePreparedPathRetiresTheOldChoiceWithoutAnEject() async throws {
        let token = "ebb.storage-prepared-remount.\(UUID())"
        let transport = ReviewFixtureTransport.shared
        await transport.register(token, reviews: [])
        addTeardownBlock { await transport.unregister(token) }
        let (client, session) = try client(token); defer { session.invalidateAndCancel() }
        let state = StoragePickerState()
        let mount = "/Volumes/Studio Archive"
        await transport.respondWith(token, path: "/storage/locations", data: try StoragePickerFixture.data())
        await state.load(client: client)
        let current = try XCTUnwrap(state.phase.sources.first { $0.path == mount })
        let identity = try XCTUnwrap(current.rootIdentity)
        state.selectedID = current.id
        await transport.respondWith(token, method: "POST", path: "/storage/selection",
            data: try JSONSerialization.data(withJSONObject: ["readable": true, "path": mount, "identity": identity]))
        await state.inspectSelection(client: client)
        let attempt = try XCTUnwrap(state.scanAttempt(client: client))
        XCTAssertTrue(state.volumeMounted(at: mount))
        XCTAssertNil(state.preparedSelection(client: client))
        XCTAssertEqual(state.selected, current, "The current row stays visible while the catalog reloads")
        let confirmation = await state.confirmSelection(attempt)
        XCTAssertNil(confirmation)

        await transport.respondWith(token, path: "/storage/locations", data: try StoragePickerFixture.data(diskIdentity: "mac1:1:2:0:replacement"))
        await state.load(client: client)
        XCTAssertNil(state.selectedID)
        XCTAssertTrue(state.actionMessage?.contains("changed") == true)
        let writes = await transport.writes(token)
        XCTAssertEqual(writes, ["selection"])
    }

    func testNewMountRetiresAnEarlierCatalogReadAndRevalidatesTheCurrentChoice() async throws {
        let token = "ebb.storage-read-before-mount.\(UUID())"
        let transport = ReviewFixtureTransport.shared
        await transport.register(token, reviews: [])
        let (client, session) = try client(token); defer { session.invalidateAndCancel() }
        let state = StoragePickerState()
        let mount = "/Volumes/Studio Archive"
        await transport.respondWith(token, path: "/storage/locations", data: try StoragePickerFixture.data(count: 0, includeExternalDisk: false))
        await state.load(client: client)
        let current = try XCTUnwrap(state.phase.sources.first)
        let identity = try XCTUnwrap(current.rootIdentity)
        state.selectedID = current.id
        let capture = try JSONSerialization.data(withJSONObject: ["readable": true, "path": current.path, "identity": identity])
        await transport.respondWith(token, method: "POST", path: "/storage/selection", data: capture)
        await state.inspectSelection(client: client)
        XCTAssertEqual(state.preparedSelection(client: client)?.identity, identity)
        XCTAssertFalse(state.volumeMounted(at: "/"))
        XCTAssertFalse(state.volumeMounted(at: current.path))

        let previous = state.phase
        await transport.respondWith(token, path: "/storage/locations",
            data: try StoragePickerFixture.data(count: 0, diskIdentity: "stale-catalog", includeExternalDisk: false))
        let gate = await transport.hold(token, endpoint: "locations")
        let olderRead = Task { await state.load(client: client) }
        await gate.waitUntilHeld()
        XCTAssertTrue(state.volumeMounted(at: mount))
        XCTAssertNil(state.preparedSelection(client: client))
        await gate.release(); await olderRead.value
        XCTAssertEqual(state.phase, previous)
        XCTAssertEqual(state.selected, current)
        XCTAssertTrue(state.refreshing)
        await state.inspectSelection(client: client)
        let writesBeforeRefresh = await transport.writes(token)
        XCTAssertEqual(writesBeforeRefresh, ["selection"])

        await transport.respondWith(token, path: "/storage/locations", data: try StoragePickerFixture.data(count: 0))
        await state.load(client: client)
        XCTAssertEqual(state.selected, current)
        XCTAssertTrue(state.phase.sources.contains { $0.path == mount })
        XCTAssertNil(state.preparedSelection(client: client))
        await state.inspectSelection(client: client)
        XCTAssertEqual(state.preparedSelection(client: client)?.identity, identity)
        let writes = await transport.writes(token)
        XCTAssertEqual(writes, ["selection", "selection"])
        await transport.unregister(token)
    }

}
