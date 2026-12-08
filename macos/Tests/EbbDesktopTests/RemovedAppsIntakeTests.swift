import Combine
import EbbCore
import XCTest
@testable import EbbDesktop

@MainActor
final class RemovedAppsIntakeTests: XCTestCase {
    func testForegroundInspectionWaitsForMetadataPublicationWithoutStartingAnEarlyRequest() async throws {
        let candidate = AppPresenceFixtureClient.candidate(), feed = AppLibraryFeedFixture()
        let backend = AppPresenceFixtureClient(initialCandidates: [candidate])
        let watch = RemovedAppsState(freshness: AppLibraryFreshnessState(open: { _ in feed.feed }))
        let inspector = AppInspectionState(), inspectorClient = AppInspectionFixtureClient(report: report(candidate))
        addTeardownBlock { await backend.releaseAll(); await inspector.stop(); await watch.stop() }
        await start(watch, backend)
        let readiness = inspector.$phase.sink { watch.setEligible(!$0.isBusy) }
        await backend.holdRefreshes()
        let held = expectation(description: "Metadata read held")
        await backend.expect("refresh", held)
        let metadata = watch.refresh()
        await fulfillment(of: [held], timeout: 2)
        let ready = expectation(description: "Inspector starts after metadata publication")
        let observation = inspector.$phase.sink { if $0.ready != nil { ready.fulfill() } }
        inspector.inspect(candidate.application, presence: try XCTUnwrap(watch.selection), client: inspectorClient) { [weak watch] in
            try await watch?.waitForCurrentRead()
        }
        let early = await inspectorClient.startedRequests(); XCTAssertTrue(early.isEmpty)
        XCTAssertTrue(inspector.isBusy)
        await backend.releaseReads(); await metadata.value
        await fulfillment(of: [ready], timeout: 2)
        let requests = await inspectorClient.startedRequests(); XCTAssertEqual(requests.count, 1)
        observation.cancel(); readiness.cancel()
        await inspector.stop(); await watch.stop()
    }

    func testCancellingAnInspectorWaitingForMetadataDoesNotWaitForOrCancelThatRead() async throws {
        let candidate = AppPresenceFixtureClient.candidate(), feed = AppLibraryFeedFixture()
        let backend = AppPresenceFixtureClient(initialCandidates: [candidate])
        let watch = RemovedAppsState(freshness: AppLibraryFreshnessState(open: { _ in feed.feed }))
        let inspector = AppInspectionState(), inspectorClient = AppInspectionFixtureClient(report: report(candidate))
        addTeardownBlock { await backend.releaseAll(); await inspector.stop(); await watch.stop() }
        await start(watch, backend)
        await backend.holdRefreshes()
        let held = expectation(description: "Metadata read held"), waiting = expectation(description: "Inspector preflight waiting")
        await backend.expect("refresh", held)
        let metadata = watch.refresh()
        await fulfillment(of: [held], timeout: 2)
        inspector.inspect(candidate.application, presence: try XCTUnwrap(watch.selection), client: inspectorClient) { [weak watch] in
            waiting.fulfill(); try await watch?.waitForCurrentRead()
        }
        await fulfillment(of: [waiting], timeout: 2)
        let stopped = expectation(description: "Cancellation releases only the preflight waiter")
        let retirement = inspector.cancel()
        let completion = Task { await retirement.value; stopped.fulfill() }
        await fulfillment(of: [stopped], timeout: 2)
        XCTAssertTrue(watch.isRequesting)
        let requests = await inspectorClient.startedRequests(); XCTAssertTrue(requests.isEmpty)
        await backend.releaseReads(); await metadata.value; await completion.value
        await inspector.stop(); await watch.stop()
    }

    private func start(_ watch: RemovedAppsState, _ client: AppPresenceFixtureClient) async {
        let ready = expectation(description: "Watch ready")
        let observation = watch.$phase.sink { if $0 == .watching { ready.fulfill() } }
        watch.start(client: client, paths: [])
        await fulfillment(of: [ready], timeout: 2); observation.cancel()
    }
    private func report(_ candidate: ApplicationPresenceCandidate) -> ApplicationInspectionReport {
        ApplicationInspectionReport(application: candidate.application, locations: [ApplicationInspectionLocation(path: "/Users/sample/Library/Preferences/org.example.fixture.plist", role: "data", state: "measured", bytes: 4096, alloc: 4096)], complete: true, applicationMissing: true)
    }
}
