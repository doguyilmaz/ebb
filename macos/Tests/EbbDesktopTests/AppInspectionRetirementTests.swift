import Combine
import EbbCore
import Foundation
import XCTest
@testable import EbbDesktop

@MainActor
final class AppInspectionRetirementTests: XCTestCase {
    private let app = ApplicationMetadata(name: "Original", bundleId: "com.example.Studio", path: "/Applications/Original.app")

    func testRapidSelectionsRetainTheOwnerWhoseCancellationFailed() async throws {
        let client = AppInspectionFixtureClient(), state = AppInspectionState()
        let firstReady = expectation(description: "Original inspection ready")
        let first = state.$phase.sink { if $0.ready != nil { firstReady.fulfill() } }
        state.inspect(app, client: client, paths: [])
        await fulfillment(of: [firstReady], timeout: 3); first.cancel()
        let originalID = try XCTUnwrap(state.phase.ready?.id)
        await client.holdCancellation(refusing: true)
        state.inspect(app, client: client, paths: [])
        await client.waitForCancellations(1)
        let latest = ApplicationMetadata(name: "Latest", bundleId: "org.example.latest", path: "/Applications/Latest.app")
        let settled = expectation(description: "Latest selection settled")
        let observation = state.$phase.sink { phase in
            if case .failed(let shown, _) = phase, shown.path == latest.path { settled.fulfill() }
            else if phase.ready?.report.application.path == latest.path { settled.fulfill() }
        }
        state.inspect(latest, client: client, paths: [])
        await client.releaseCancellation()
        await fulfillment(of: [settled], timeout: 3); observation.cancel()
        let requests = await client.startedRequests()
        XCTAssertEqual(requests.map(\.id), [originalID], "Queued selections cannot forget a failed retirement")
        XCTAssertNil(state.phase.ready)
        if case .failed(let shown, _) = state.phase { XCTAssertEqual(shown.path, latest.path) }
        else { XCTFail("The cancellation failure must remain visible") }
        await client.allowCancellation(); await state.stop()
    }

    func testCancellationAcknowledgementMustMatchTheOwnerAndBeTerminal() async {
        let client = AppInspectionFixtureClient()
        let job = AppInspectionJob(client: client, app: app, paths: [])
        job.started = true
        for (id, phase) in [("another-owner", "cancelled"), ("another-owner", "failed"),
                            (job.request.id, "running"), (job.request.id, "ready")] {
            await client.replyToCancellation(.init(id: id, path: app.path, state: phase, created: "", expires: ""))
            let released = await job.release()
            XCTAssertFalse(released, "Unrelated or unfinished acknowledgement cannot release ownership")
        }
        for phase in ["cancelled", "failed"] {
            let retiring = AppInspectionJob(client: client, app: app, paths: [])
            retiring.started = true
            await client.replyToCancellation(.init(id: retiring.request.id, path: app.path, state: phase, created: "", expires: ""))
            let released = await retiring.release()
            XCTAssertTrue(released, "The matching terminal response has no retained inspection")
        }
    }

    func testQueuedMissingAppSelectionIsVisibleWhilePriorOwnerRetires() async {
        let client = AppInspectionFixtureClient(holdFirstStart: true), state = AppInspectionState()
        state.inspect(app, client: client, paths: [])
        await client.waitForStarts(1)
        await client.holdCancellation(refusing: false)
        let selection = ApplicationPresenceSelection(session: "observed-session", candidate: "missing-app")
        state.inspect(app, presence: selection, client: client)
        XCTAssertEqual(state.presenceSelection, selection)
        await client.waitForCancellations(1)
        let stop = state.cancel()
        await client.releaseCancellation(); await client.releaseStart(); await stop.value
        XCTAssertNil(state.presenceSelection)
    }

    func testStoppingARecheckKeepsHistoricalFilesReadOnlyThroughConfirmationAndRetry() async throws {
        let cache = "/Users/sample/Library/Caches/com.example.Studio"
        for refusesStop in [false, true] {
            let client = AppInspectionFixtureClient(), state = AppInspectionState()
            let firstReady = expectation(description: "First check")
            let initial = state.$phase.sink { if $0.ready != nil { firstReady.fulfill() } }
            state.inspect(app, client: client, paths: [])
            await fulfillment(of: [firstReady], timeout: 3); initial.cancel()
            let previous = try XCTUnwrap(state.phase.ready)
            state.selected = [cache]

            await client.holdNextWaits()
            state.inspect(app, client: client, paths: [])
            await client.waitForStarts(2)
            await client.holdCancellation(refusing: refusesStop)
            let interrupt = try XCTUnwrap(state.stopCheck())
            await client.waitForCancellations(2)
            XCTAssertTrue(state.phase.isBusy)
            XCTAssertFalse(state.phase.canStop)
            XCTAssertNil(state.stopCheck())
            XCTAssertEqual(state.phase.displayed?.id, previous.id)
            XCTAssertNil(state.phase.ready)
            XCTAssertEqual(state.selected, [cache])

            await client.releaseCancellation(); await interrupt.value
            guard case let .stopped(application, earlier, confirmation) = state.phase else {
                XCTFail("The user’s stop should stay visible")
                return
            }
            XCTAssertEqual(application.path, app.path)
            XCTAssertEqual(earlier?.id, previous.id)
            XCTAssertEqual(confirmation.message != nil, refusesStop)
            XCTAssertFalse(state.phase.allowsAutomaticCheck)
            XCTAssertFalse(state.isBusy)
            XCTAssertNil(state.phase.ready)
            XCTAssertEqual(state.selected, [cache])

            let retried = expectation(description: "A fresh check")
            let observation = state.$phase.sink { if $0.ready != nil { retried.fulfill() } }
            await client.allowCancellation(); await client.releaseWaits()
            state.inspect(app, client: client, paths: [])
            await fulfillment(of: [retried], timeout: 3); observation.cancel()
            XCTAssertNotEqual(state.phase.ready?.id, previous.id)
            XCTAssertEqual(state.selected, [cache])
            await state.stop()
            XCTAssertNil(state.phase.displayed)
        }
    }

    func testStoppingTheFirstCheckDoesNotRestartItAutomaticallyOrPublishALateResult() async throws {
        let fixture = AppInspectionFixtureClient(holdFirstStart: true), store = EbbStore()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: configuration); defer { session.invalidateAndCancel() }
        let url = try XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1"))
        store.connection = .ready(try EbbClient(baseURL: url, token: "stop-inspection-test", session: session))
        store.engineCapabilities = ["direct-app-inspection-v1"]
        store.section = .apps
        let state = store.appInspection
        state.inspect(app, client: fixture, paths: [])
        await fixture.waitForStarts(1)
        let stop = try XCTUnwrap(state.stopCheck())
        await fixture.waitForCancellations(1)
        await fixture.releaseStart(); await stop.value
        guard case .stopped(_, nil, .confirmed) = state.phase else { return XCTFail("Expected the stopped first check") }
        store.inspectApplication(app)
        guard case .stopped(_, nil, .confirmed) = state.phase else { return XCTFail("Automatic admission restarted the check") }
        XCTAssertNil(state.phase.ready)
        await store.stop()
    }
}
