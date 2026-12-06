import Combine
import EbbCore
import XCTest
@testable import EbbDesktop

@MainActor
final class RemovedAppsStartupTests: XCTestCase {
    func testBaselineBusyRetiresItsNonceAndResumesOnlyAfterANewReadinessCheckpoint() async {
        let feed = AppLibraryFeedFixture(), client = AppPresenceFixtureClient(holdFirstStart: true)
        await client.setBusyStarts(1)
        let state = RemovedAppsState(freshness: AppLibraryFreshnessState(open: { _ in feed.feed }))
        addTeardownBlock { await client.releaseAll(); await state.stop() }
        let started = expectation(description: "Initial baseline held"), retired = expectation(description: "Rejected baseline nonce retired")
        await client.expect("start", started); await client.expect("stop", retired)
        let ready = expectation(description: "Watch resumes after foreground completion")
        let observation = state.$phase.sink { if $0 == .watching { ready.fulfill() } }
        state.start(client: client, paths: [])
        await fulfillment(of: [started], timeout: 2)
        state.setEligible(false)
        await client.releaseStarts(); await fulfillment(of: [retired], timeout: 2)
        let waiting = await client.counts(); XCTAssertEqual(waiting["start"], 1)
        state.setEligible(true)
        await fulfillment(of: [ready], timeout: 2); observation.cancel()
        let ids = await client.ids()
        XCTAssertEqual(ids.started.count, 2)
        XCTAssertEqual(Set(ids.started).count, 2)
        XCTAssertTrue(ids.stopped.contains(ids.started[0]))
        await state.stop()
    }

    func testForegroundCompletionDuringHeldBaselineIsNotLost() async {
        let feed = AppLibraryFeedFixture(), client = AppPresenceFixtureClient(holdFirstStart: true)
        await client.setBusyStarts(1)
        let state = RemovedAppsState(freshness: AppLibraryFreshnessState(open: { _ in feed.feed }))
        addTeardownBlock { await client.releaseAll(); await state.stop() }
        let started = expectation(description: "Baseline admitted"), ready = expectation(description: "Earlier completion checkpoint retained")
        await client.expect("start", started)
        let observation = state.$phase.sink { if $0 == .watching { ready.fulfill() } }
        state.start(client: client, paths: [])
        await fulfillment(of: [started], timeout: 2)
        state.setEligible(false); state.setEligible(true)
        await client.releaseStarts()
        await fulfillment(of: [ready], timeout: 2); observation.cancel()
        let counts = await client.counts(); XCTAssertEqual(counts["start"], 2)
        XCTAssertEqual(counts["stop"], 1)
        let maximum = await client.maxConcurrentReads(); XCTAssertEqual(maximum, 1)
        await state.stop()
    }

    func testEachBusyAttemptRequiresANewerExternalCheckpoint() async {
        let feed = AppLibraryFeedFixture(), client = AppPresenceFixtureClient()
        await client.setBusyStarts(2)
        let state = RemovedAppsState(freshness: AppLibraryFreshnessState(open: { _ in feed.feed }))
        addTeardownBlock { await client.releaseAll(); await state.stop() }
        state.start(client: client, paths: [])
        await wait(for: .waiting, in: state)
        let first = await client.counts(); XCTAssertEqual(first["start"], 1)
        await state.refresh().value; await state.dismiss(String(repeating: "a", count: 32)).value
        let noReads = await client.counts(); XCTAssertNil(noReads["refresh"]); XCTAssertNil(noReads["dismiss"])
        let secondRetired = expectation(description: "Second busy nonce retired")
        await client.expect("stop", count: 2, secondRetired)
        state.setEligible(true)
        await fulfillment(of: [secondRetired], timeout: 2)
        await wait(for: .waiting, in: state)
        let second = await client.counts(); XCTAssertEqual(second["start"], 2)
        state.setEligible(true)
        await wait(for: .watching, in: state)
        let ids = await client.ids()
        XCTAssertEqual(ids.started.count, 3); XCTAssertEqual(Set(ids.started).count, 3)
        XCTAssertTrue(ids.stopped.contains(ids.started[0])); XCTAssertTrue(ids.stopped.contains(ids.started[1]))
        await state.stop()
    }

    func testStoppingQueuedStartupDrainsTheWaiterAndNeverStartsFromLaterReadiness() async {
        let feed = AppLibraryFeedFixture(), client = AppPresenceFixtureClient()
        await client.setBusyStarts(1)
        let state = RemovedAppsState(freshness: AppLibraryFreshnessState(open: { _ in feed.feed }))
        addTeardownBlock { await client.releaseAll(); await state.stop() }
        state.start(client: client, paths: [])
        await wait(for: .waiting, in: state)
        await state.stop(); state.setEligible(true)
        let counts = await client.counts(); XCTAssertEqual(counts["start"], 1); XCTAssertEqual(counts["stop"], 1)
        XCTAssertEqual(state.phase, .off); XCTAssertNil(state.session)
    }

    func testQueuedStartupDoesNotRetainItsState() async {
        let feed = AppLibraryFeedFixture(), client = AppPresenceFixtureClient()
        await client.setBusyStarts(1)
        addTeardownBlock { await client.releaseAll() }
        var state: RemovedAppsState? = RemovedAppsState(freshness: AppLibraryFreshnessState(open: { _ in feed.feed }))
        state?.start(client: client, paths: [])
        await wait(for: .waiting, in: state!)
        weak let released = state
        state = nil
        XCTAssertNil(released)
        let counts = await client.counts(); XCTAssertEqual(counts["start"], 1); XCTAssertEqual(counts["stop"], 1)
    }

    func testInitiallyBusyOwnerQueuesWithoutPostingAndDoesNotAdmitManualReads() async {
        let feed = AppLibraryFeedFixture(), client = AppPresenceFixtureClient()
        let state = RemovedAppsState(freshness: AppLibraryFreshnessState(open: { _ in feed.feed }))
        addTeardownBlock { await client.releaseAll(); await state.stop() }
        state.setEligible(false); state.start(client: client, paths: [])
        await wait(for: .waiting, in: state)
        await state.refresh().value
        let before = await client.counts(); XCTAssertTrue(before.isEmpty)
        state.setEligible(true)
        await wait(for: .watching, in: state)
        let after = await client.counts(); XCTAssertEqual(after["start"], 1)
        await state.stop()
    }

    func testInFlightBaselineCannotPublishManualRefreshOrDismissal() async {
        let feed = AppLibraryFeedFixture(), client = AppPresenceFixtureClient(holdFirstStart: true)
        let state = RemovedAppsState(freshness: AppLibraryFreshnessState(open: { _ in feed.feed }))
        addTeardownBlock { await client.releaseAll(); await state.stop() }
        let started = expectation(description: "Baseline held")
        await client.expect("start", started)
        state.start(client: client, paths: [])
        await fulfillment(of: [started], timeout: 2)
        await state.refresh().value; await state.dismiss(String(repeating: "a", count: 32)).value
        let before = await client.counts(); XCTAssertNil(before["refresh"]); XCTAssertNil(before["dismiss"])
        XCTAssertEqual(state.phase, .starting); XCTAssertNil(state.session)
        await client.releaseStarts(); await wait(for: .watching, in: state)
        let maximum = await client.maxConcurrentReads(); XCTAssertEqual(maximum, 1)
        await state.stop()
    }

    func testFailedBusyNonceReleaseNeverBecomesAnAutomaticRetry() async {
        let feed = AppLibraryFeedFixture(), client = AppPresenceFixtureClient()
        await client.setBusyStarts(1); await client.setStopFailure(true)
        let state = RemovedAppsState(freshness: AppLibraryFreshnessState(open: { _ in feed.feed }))
        addTeardownBlock { await client.releaseAll(); await state.stop() }
        let failed = expectation(description: "Release failure requires attention")
        let observation = state.$phase.sink { if case .failed = $0 { failed.fulfill() } }
        state.start(client: client, paths: [])
        await fulfillment(of: [failed], timeout: 2); observation.cancel()
        state.setEligible(true)
        let before = await client.counts(); XCTAssertEqual(before["start"], 1)
        await client.setStopFailure(false)
        state.start(client: client, paths: [])
        await wait(for: .watching, in: state)
        let after = await client.counts(); XCTAssertEqual(after["start"], 2)
        await state.stop()
    }

    func testReadinessBurstDuringHeldBaselineRetainsOnlyOneNewAdmission() async {
        let feed = AppLibraryFeedFixture(), client = AppPresenceFixtureClient(holdFirstStart: true)
        await client.setBusyStarts(2)
        let state = RemovedAppsState(freshness: AppLibraryFreshnessState(open: { _ in feed.feed }))
        addTeardownBlock { await client.releaseAll(); await state.stop() }
        let started = expectation(description: "Baseline held before readiness burst"), retiredTwice = expectation(description: "Only the retained checkpoint was admitted")
        await client.expect("start", started); await client.expect("stop", count: 2, retiredTwice)
        state.start(client: client, paths: [])
        await fulfillment(of: [started], timeout: 2)
        for _ in 0..<10_000 { state.setEligible(true) }
        await client.releaseStarts(); await fulfillment(of: [retiredTwice], timeout: 2)
        await wait(for: .waiting, in: state)
        let before = await client.counts(); XCTAssertEqual(before["start"], 2)
        state.setEligible(true); await wait(for: .watching, in: state)
        let after = await client.counts(); XCTAssertEqual(after["start"], 3)
        let maximum = await client.maxConcurrentReads(); XCTAssertEqual(maximum, 1)
        await state.stop()
    }

    func testReplacingQueuedWatchUsesOnlyTheNewClientAndCapturedRecipe() async {
        let feed = AppLibraryFeedFixture(), first = AppPresenceFixtureClient(), second = AppPresenceFixtureClient()
        await first.setBusyStarts(1)
        let state = RemovedAppsState(freshness: AppLibraryFreshnessState(open: { _ in feed.feed }))
        addTeardownBlock { await first.releaseAll(); await second.releaseAll(); await state.stop() }
        state.start(client: first, paths: ["/owned/First"])
        await wait(for: .waiting, in: state)
        state.setEligible(false)
        state.start(client: second, paths: ["/owned/Second"])
        await wait(for: .waiting, in: state)
        let before = await second.requests(); XCTAssertTrue(before.isEmpty)
        state.setEligible(true); await wait(for: .watching, in: state)
        let original = await first.requests(), current = await second.requests()
        XCTAssertEqual(original.count, 1); XCTAssertEqual(current.count, 1)
        XCTAssertEqual(original.first?.paths, ["/owned/First"])
        XCTAssertEqual(current.first?.paths, ["/owned/Second"])
        XCTAssertNotEqual(original.first?.id, current.first?.id)
        await state.stop()
        let oldIDs = await first.ids(), newIDs = await second.ids()
        XCTAssertEqual(oldIDs.stopped, original.map(\.id))
        XCTAssertEqual(newIDs.stopped, current.map(\.id))
    }

    private func wait(for phase: RemovedAppsPhase, in state: RemovedAppsState) async {
        let reached = expectation(description: "Watch reaches \(phase)")
        let observation = state.$phase.sink { if $0 == phase { reached.fulfill() } }
        await fulfillment(of: [reached], timeout: 2); observation.cancel()
    }
}
