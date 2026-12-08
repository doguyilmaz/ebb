import Combine
import EbbCore
import EbbRuntime
import XCTest
@testable import EbbDesktop

@MainActor
final class RemovedAppsStateTests: XCTestCase {
    private func start(_ state: RemovedAppsState, _ client: AppPresenceFixtureClient) async {
        let ready = expectation(description: "Owned observation ready")
        let observation = state.$phase.sink { if $0 == .watching { ready.fulfill() } }
        state.start(client: client, paths: [])
        await fulfillment(of: [ready], timeout: 2); observation.cancel()
    }

    func testStopAndForgetRemovesTheRetiredNativeScopeWarning() async {
        let feed = AppLibraryFeedFixture(omittedPaths: ["/owned/missing"])
        let source = AppLibraryFreshnessState(open: { _ in feed.feed })
        let state = RemovedAppsState(freshness: source)
        let client = AppPresenceFixtureClient(initialCandidates: [AppPresenceFixtureClient.candidate()])
        addTeardownBlock { await client.releaseAll(); await state.stop() }
        let watched = expectation(description: "Native scope diagnostics available")
        let observation = source.$phase.sink { if $0 == .watching { watched.fulfill() } }
        await start(state, client)
        await fulfillment(of: [watched], timeout: 2); observation.cancel()
        XCTAssertFalse(state.listing.isEmpty); XCTAssertNotNil(state.session)
        XCTAssertEqual(state.omittedPaths, ["/owned/missing"])
        XCTAssertTrue(state.automaticChecksNeedAttention)
        await state.stop()
        XCTAssertEqual(state.phase, .off); XCTAssertNil(state.session); XCTAssertTrue(state.listing.isEmpty)
        XCTAssertTrue(state.omittedPaths.isEmpty); XCTAssertFalse(state.automaticChecksNeedAttention)
        let stopped = await feed.drain.stopped; XCTAssertTrue(stopped)
    }

    func testCancelBeforeStartAcknowledgementRetiresNonceAndDiscardsLateSnapshot() async {
        let feed = AppLibraryFeedFixture(), client = AppPresenceFixtureClient(holdFirstStart: true)
        let state = RemovedAppsState(freshness: AppLibraryFreshnessState(open: { _ in feed.feed }))
        addTeardownBlock { await client.releaseAll(); await state.stop() }
        let started = expectation(description: "Held start"), stopped = expectation(description: "Retired nonce")
        await client.expect("start", started); await client.expect("stop", stopped)
        state.start(client: client, paths: [])
        await fulfillment(of: [started], timeout: 2)
        let retirement = state.cancel()
        await fulfillment(of: [stopped], timeout: 2)
        XCTAssertEqual(state.phase, .stopping); XCTAssertNil(state.session)
        await client.releaseStarts(); await retirement.value
        XCTAssertEqual(state.phase, .off); XCTAssertNil(state.session); XCTAssertTrue(state.listing.isEmpty)
    }

    func testReplacementWaitsForRetiredStartAndUsesCapturedClientAndNonce() async {
        let feed = AppLibraryFeedFixture(), client = AppPresenceFixtureClient(holdFirstStart: true)
        let state = RemovedAppsState(freshness: AppLibraryFreshnessState(open: { _ in feed.feed }))
        addTeardownBlock { await client.releaseAll(); await state.stop() }
        let first = expectation(description: "First held start"), stopped = expectation(description: "First owner retired"), second = expectation(description: "Second start")
        await client.expect("start", first); await client.expect("stop", stopped); await client.expect("start", count: 2, second)
        state.start(client: client, paths: [])
        await fulfillment(of: [first], timeout: 2)
        state.start(client: client, paths: [])
        await fulfillment(of: [stopped], timeout: 2)
        let before = await client.counts(); XCTAssertEqual(before["start"], 1)
        await client.releaseStarts()
        await fulfillment(of: [second], timeout: 2)
        await state.stop()
        let ids = await client.ids()
        XCTAssertEqual(ids.started.count, 2); XCTAssertNotEqual(ids.started[0], ids.started[1])
        XCTAssertTrue(ids.stopped.contains(ids.started[0])); XCTAssertTrue(ids.stopped.contains(ids.started[1]))
        XCTAssertEqual(state.phase, .off)
    }

    func testLongLivedTaskDoesNotRetainStateAndLateStartReleasesItsOwner() async {
        let feed = AppLibraryFeedFixture(), client = AppPresenceFixtureClient(holdFirstStart: true)
        addTeardownBlock { await client.releaseAll() }
        var state: RemovedAppsState? = RemovedAppsState(freshness: AppLibraryFreshnessState(open: { _ in feed.feed }))
        weak var weakState = state
        let started = expectation(description: "Held start"), stopped = expectation(description: "Deallocated owner retired")
        await client.expect("start", started); await client.expect("stop", stopped)
        state?.start(client: client, paths: [])
        await fulfillment(of: [started], timeout: 2)
        state = nil; XCTAssertNil(weakState)
        await client.releaseStarts()
        await fulfillment(of: [stopped], timeout: 2)
    }

    func testBurstCoalescesAndHeartbeatNeverOverlapsHeldRefresh() async {
        let candidate = AppPresenceFixtureClient.candidate(), feed = AppLibraryFeedFixture(), clock = AppPresenceHeartbeatClock()
        let client = AppPresenceFixtureClient(initialCandidates: [candidate])
        let state = RemovedAppsState(freshness: AppLibraryFreshnessState(open: { _ in feed.feed }), waitForKeepalive: { try await clock.wait() })
        addTeardownBlock { await client.releaseAll(); await clock.releaseAll(); await state.stop() }
        await start(state, client)
        let listing = state.appListing
        let waiting = expectation(description: "Keepalive deadline armed"), skipped = expectation(description: "Busy keepalive deferred")
        await clock.expectWait(1, waiting); await clock.expectWait(2, skipped)
        await fulfillment(of: [waiting], timeout: 2)
        await client.holdRefreshes()
        let held = expectation(description: "Held metadata read"), twice = expectation(description: "One retained invalidation"), renewed = expectation(description: "Keepalive after read")
        await client.expect("refresh", held); await client.expect("refresh", count: 2, twice); await client.expect("keepalive", renewed)
        feed.continuation.yield(.initial)
        await fulfillment(of: [held], timeout: 2)
        for _ in 0..<10_000 { feed.continuation.yield(.changed) }
        state.refresh()
        await clock.tick(); await fulfillment(of: [skipped], timeout: 2)
        let busyCounts = await client.counts(); XCTAssertNil(busyCounts["keepalive"])
        await client.releaseReads(); await fulfillment(of: [twice], timeout: 2)
        let idle = expectation(description: "Refresh settled")
        let observation = state.$operation.sink { if $0 == nil { idle.fulfill() } }
        await fulfillment(of: [idle], timeout: 2); observation.cancel()
        let nextWait = expectation(description: "Keepalive loop settled")
        await clock.expectWait(3, nextWait); await clock.tick()
        await fulfillment(of: [renewed, nextWait], timeout: 2)
        XCTAssertTrue(state.appListing === listing)
        let maximum = await client.maxConcurrentReads(); XCTAssertEqual(maximum, 1)
        await state.stop()
        let stopped = await feed.drain.stopped; XCTAssertTrue(stopped)
        let counts = await client.counts(); XCTAssertEqual(counts["refresh"], 2)
    }

    func testBusyHelperWaitsForReadinessInsteadOfRetryingItself() async {
        let feed = AppLibraryFeedFixture(), client = AppPresenceFixtureClient()
        await client.setBusyReads(1)
        let state = RemovedAppsState(freshness: AppLibraryFreshnessState(open: { _ in feed.feed }))
        addTeardownBlock { await client.releaseAll(); await state.stop() }
        await start(state, client)
        let paused = expectation(description: "Helper task defers metadata")
        let waiting = state.$waitingForTask.sink { if $0 { paused.fulfill() } }
        feed.continuation.yield(.initial)
        await fulfillment(of: [paused], timeout: 2); waiting.cancel()
        let before = await client.counts(); XCTAssertEqual(before["refresh"], 1)
        let resumed = expectation(description: "Readiness resumes the dirty observation")
        let updated = state.$phase.dropFirst().sink { if $0 == .watching { resumed.fulfill() } }
        state.setEligible(true)
        await fulfillment(of: [resumed], timeout: 2); updated.cancel()
        XCTAssertFalse(state.waitingForTask)
        await state.stop()
        let after = await client.counts(); XCTAssertEqual(after["refresh"], 2)
    }

    func testPartialReadKeepsRowsButRequiresFreshCheckAndDismissalKeepsNoSelection() async {
        let feed = AppLibraryFeedFixture(), candidate = AppPresenceFixtureClient.candidate()
        let client = AppPresenceFixtureClient(initialCandidates: [candidate])
        let state = RemovedAppsState(freshness: AppLibraryFreshnessState(open: { _ in feed.feed }))
        addTeardownBlock { await client.releaseAll(); await state.stop() }
        await start(state, client)
        let listing = state.appListing
        XCTAssertNotNil(state.selection)
        await client.setPartial(true); await state.refresh().value
        XCTAssertEqual(state.count, 1); XCTAssertNil(state.selection); XCTAssertTrue(state.appListing === listing)
        await client.setPartial(false); await state.refresh().value
        XCTAssertNotNil(state.selection)
        await state.dismiss(candidate.id).value
        XCTAssertTrue(state.listing.isEmpty); XCTAssertNil(state.selectedID); XCTAssertNil(state.selection)
    }

    func testFilteringDoesNotTakeOverAnAppAndAReappearingAppLosesItsSelection() async {
        let earlier = AppPresenceFixtureClient.candidate(1, name: "Archive Studio")
        let other = AppPresenceFixtureClient.candidate(2, name: "Motion Mixer")
        let feed = AppLibraryFeedFixture()
        let client = AppPresenceFixtureClient(initialCandidates: [earlier, other])
        let state = RemovedAppsState(freshness: AppLibraryFreshnessState(open: { _ in feed.feed }))
        addTeardownBlock { await client.releaseAll(); await state.stop(); feed.continuation.finish() }
        await start(state, client)
        state.selectedID = earlier.id
        let selected = state.selection
        state.query = "Motion Mixer"
        XCTAssertEqual(state.listing.map(\.id), [other.id])
        XCTAssertEqual(state.selection, selected)
        XCTAssertTrue(state.selectionOutsideSearch)

        await client.setCandidates([other])
        await state.refresh().value
        XCTAssertNil(state.selected)
        XCTAssertNil(state.selection)
        XCTAssertFalse(state.selectionOutsideSearch)
        XCTAssertEqual(state.listing.map(\.id), [other.id])
        state.selectedID = other.id
        XCTAssertEqual(state.selection?.candidate, other.id)
    }

    func testFailedReleaseBlocksSameClientReplacementUntilExplicitRetry() async {
        let feed = AppLibraryFeedFixture(), client = AppPresenceFixtureClient()
        let state = RemovedAppsState(freshness: AppLibraryFreshnessState(open: { _ in feed.feed }))
        addTeardownBlock { await client.releaseAll(); await state.stop() }
        await start(state, client)
        await client.setStopFailure(true); await state.stop()
        let failed = expectation(description: "Unreleased owner blocks replacement")
        let observation = state.$phase.dropFirst().sink { if case .failed = $0 { failed.fulfill() } }
        state.start(client: client, paths: [])
        await fulfillment(of: [failed], timeout: 2); observation.cancel()
        let blocked = await client.counts(); XCTAssertEqual(blocked["start"], 1)
        await client.setStopFailure(false)
        await start(state, client)
        let retried = await client.counts(); XCTAssertEqual(retried["start"], 2)
        await state.stop()
    }

    func testUnsupportedWatchRootIsReportedAndMetadataRemainsManuallyCheckable() async {
        let feed = AppLibraryFeedFixture(), client = AppPresenceFixtureClient()
        await client.setLocations(["/", "/owned/Applications", "/owned/Applications"])
        let opened = expectation(description: "Only supported distinct roots are watched")
        let state = RemovedAppsState(freshness: AppLibraryFreshnessState(open: { paths in
            XCTAssertEqual(paths, ["/owned/Applications"]); opened.fulfill(); return feed.feed
        }))
        addTeardownBlock { await client.releaseAll(); await state.stop() }
        await start(state, client); await fulfillment(of: [opened], timeout: 2)
        XCTAssertEqual(state.omittedPaths, ["/"])
        await state.refresh().value
        XCTAssertEqual(state.phase, .watching); XCTAssertTrue(state.automaticChecksNeedAttention)
        await state.stop()
    }

    func testExpiredServerOwnerClearsCandidatesAndDrainsItsCapturedJob() async {
        let feed = AppLibraryFeedFixture(), client = AppPresenceFixtureClient(initialCandidates: [AppPresenceFixtureClient.candidate()])
        let state = RemovedAppsState(freshness: AppLibraryFreshnessState(open: { _ in feed.feed }))
        addTeardownBlock { await client.releaseAll(); await state.stop() }
        await start(state, client)
        let stopped = expectation(description: "Expired owner released")
        await client.expect("stop", stopped); await client.setExpired(true)
        await state.refresh().value
        await fulfillment(of: [stopped], timeout: 2)
        XCTAssertNil(state.session); XCTAssertTrue(state.listing.isEmpty); XCTAssertNil(state.selection)
        if case .failed = state.phase {} else { XCTFail("Expired owner retained an enabled watch") }
        await state.stop()
    }

    func testOverBudgetOrDuplicateHistoryCannotBecomeNativeSelection() async {
        let feed = AppLibraryFeedFixture(), candidate = AppPresenceFixtureClient.candidate()
        let client = AppPresenceFixtureClient(initialCandidates: Array(repeating: candidate, count: 129))
        let state = RemovedAppsState(freshness: AppLibraryFreshnessState(open: { _ in feed.feed }))
        addTeardownBlock { await client.releaseAll(); await state.stop() }
        let failed = expectation(description: "Unsupported history refused")
        let observation = state.$phase.sink { if case .failed = $0 { failed.fulfill() } }
        state.start(client: client, paths: [])
        await fulfillment(of: [failed], timeout: 2); observation.cancel()
        XCTAssertNil(state.session); XCTAssertTrue(state.listing.isEmpty); XCTAssertNil(state.selection)
        await state.stop()
    }

    func testStopDrainsHeldManualReadBeforeReplacementCanStart() async {
        let feed = AppLibraryFeedFixture(), client = AppPresenceFixtureClient()
        let state = RemovedAppsState(freshness: AppLibraryFreshnessState(open: { _ in feed.feed }))
        addTeardownBlock { await client.releaseAll(); await state.stop() }
        await start(state, client)
        await client.holdRefreshes()
        let held = expectation(description: "Manual metadata request held"), stopped = expectation(description: "Old owner stopped"), replaced = expectation(description: "Replacement begins after drain")
        await client.expect("refresh", held); await client.expect("stop", stopped); await client.expect("start", count: 2, replaced)
        let read = state.refresh()
        await fulfillment(of: [held], timeout: 2)
        let retirement = state.cancel()
        await fulfillment(of: [stopped], timeout: 2)
        state.start(client: client, paths: [])
        let before = await client.counts(); XCTAssertEqual(before["start"], 1)
        await client.releaseReads(); await read.value; await retirement.value
        await fulfillment(of: [replaced], timeout: 2)
        let maximum = await client.maxConcurrentReads(); XCTAssertEqual(maximum, 1)
        await state.stop()
    }

    func testHeldBackgroundReadDoesNotKeepDeallocatedStateAlive() async {
        let feed = AppLibraryFeedFixture(), client = AppPresenceFixtureClient()
        addTeardownBlock { await client.releaseAll() }
        var state: RemovedAppsState? = RemovedAppsState(freshness: AppLibraryFreshnessState(open: { _ in feed.feed }))
        await start(state!, client)
        weak var weakState = state
        await client.holdRefreshes()
        let held = expectation(description: "Background read held"), stopped = expectation(description: "Deallocated watch eventually released")
        await client.expect("refresh", held); await client.expect("stop", stopped)
        feed.continuation.yield(.initial)
        await fulfillment(of: [held], timeout: 2)
        state = nil; XCTAssertNil(weakState)
        await client.releaseReads()
        await fulfillment(of: [stopped], timeout: 2)
    }
}
