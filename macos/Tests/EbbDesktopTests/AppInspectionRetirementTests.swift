import Combine
import EbbCore
import Foundation
import XCTest
@testable import EbbDesktop

@MainActor
final class AppInspectionRetirementTests: XCTestCase {
    private let app = ApplicationMetadata(name: "Original", bundleId: "org.example.original", path: "/Applications/Original.app")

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
        for (id, phase) in [("another-owner", "cancelled"), (job.request.id, "running")] {
            await client.replyToCancellation(.init(id: id, path: app.path, state: phase, created: "", expires: ""))
            let released = await job.release()
            XCTAssertFalse(released, "Unrelated or unfinished acknowledgement cannot release ownership")
        }
        await client.replyToCancellation(.init(id: job.request.id, path: app.path, state: "cancelled", created: "", expires: ""))
        let released = await job.release()
        XCTAssertTrue(released)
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
}
