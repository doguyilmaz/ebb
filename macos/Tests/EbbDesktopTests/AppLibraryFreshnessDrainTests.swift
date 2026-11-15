import Combine
import EbbCore
import EbbRuntime
import XCTest
@testable import EbbDesktop

@MainActor
final class AppLibraryFreshnessDrainTests: XCTestCase {
    func testReplacementDrainsAnOpeningSourceBeforeOpeningAnother() async {
        let first = AppLibraryFeedFixture(omittedPaths: ["/old/missing"]), second = AppLibraryFeedFixture()
        let gate = AppLibraryStopGate(), events = AppLibraryLifetimeEvents()
        let old = AppLibraryChangeFeed(changes: first.feed.changes, omittedPaths: first.feed.omittedPaths, cancel: first.feed.cancel,
            stop: { await first.feed.stop(); await events.record("old-stopped") })
        let state = AppLibraryFreshnessState(open: { paths in
            if paths == ["/old"] {
                await gate.wait()
                await events.record(Task.isCancelled ? "old-open-cancelled" : "old-open-active")
                return old
            }
            await events.record("new-opened"); return second.feed
        })
        let original = Task { await state.observe(paths: ["/old"]) { .updated } }
        await gate.waitUntilEntered()
        let stopping = Task { await state.stop() }
        await stoppingStarted(state)
        let replacement = Task { await state.observe(paths: ["/new"]) { .updated } }
        addTeardownBlock { await gate.release(); original.cancel(); replacement.cancel(); await stopping.value; await original.value; await replacement.value; await state.stop() }
        await preparing(state)
        let before = await events.events(); XCTAssertTrue(before.isEmpty)
        await gate.release(); await stopping.value; await original.value
        await watching(state)
        let order = await events.events(); XCTAssertEqual(order, ["old-open-cancelled", "old-stopped", "new-opened"])
        XCTAssertTrue(state.omittedPaths.isEmpty); XCTAssertTrue(state.issues.isEmpty)
        replacement.cancel(); await replacement.value
    }

    func testStopCancelsAndDrainsRefreshBeforeReplacementAndRejectsLateWarning() async {
        let first = AppLibraryFeedFixture(omittedPaths: ["/old/missing"]), second = AppLibraryFeedFixture()
        let gate = AppLibraryStopGate(), events = AppLibraryLifetimeEvents()
        let old = AppLibraryChangeFeed(changes: first.feed.changes, omittedPaths: first.feed.omittedPaths, cancel: first.feed.cancel,
            stop: { await first.feed.stop(); await events.record("old-stopped") })
        let state = AppLibraryFreshnessState(open: { paths in
            if paths == ["/old"] { return old }
            await events.record("new-opened"); return second.feed
        })
        let issue = ApplicationCatalogueIssue(path: "/old/unavailable", message: "Late retired warning")
        let original = Task { await state.observe(paths: ["/old"]) {
            await gate.wait()
            await events.record(Task.isCancelled ? "old-refresh-cancelled" : "old-refresh-active")
            return .incomplete([issue])
        } }
        first.continuation.yield(.initial); await gate.waitUntilEntered()
        let stopping = Task { await state.stop() }
        await stoppingStarted(state)
        XCTAssertTrue(state.omittedPaths.isEmpty)
        let replacement = Task { await state.observe(paths: ["/new"]) { .updated } }
        addTeardownBlock { await gate.release(); original.cancel(); replacement.cancel(); await stopping.value; await original.value; await replacement.value; await state.stop() }
        await preparing(state)
        let before = await events.events(); XCTAssertTrue(before.isEmpty)
        await gate.release(); await stopping.value; await original.value
        await watching(state)
        let order = await events.events(); XCTAssertEqual(order, ["old-refresh-cancelled", "old-stopped", "new-opened"])
        XCTAssertTrue(state.omittedPaths.isEmpty); XCTAssertTrue(state.issues.isEmpty)
        replacement.cancel(); await replacement.value
    }

    func testCancellingObserverClearsItsWarningsAndDrainsItsFeed() async {
        let source = AppLibraryFeedFixture(omittedPaths: ["/old/missing"])
        let state = AppLibraryFreshnessState(open: { _ in source.feed })
        let issue = ApplicationCatalogueIssue(path: "/old/unavailable", message: "Retired scope")
        let warned = expectation(description: "Old diagnostics established")
        let observation = state.$phase.sink { if $0.needsAttention { warned.fulfill() } }
        let task = Task { await state.observe(paths: ["/old"]) { .incomplete([issue]) } }
        source.continuation.yield(.initial)
        await fulfillment(of: [warned], timeout: 2); observation.cancel()
        task.cancel(); await task.value
        XCTAssertEqual(state.phase, .off)
        XCTAssertTrue(state.omittedPaths.isEmpty); XCTAssertTrue(state.issues.isEmpty)
        let stopped = await source.drain.stopped; XCTAssertTrue(stopped)
    }

    private func stoppingStarted(_ state: AppLibraryFreshnessState) async {
        let stopped = expectation(description: "Retirement clears visible state before draining")
        let observation = state.$phase.sink { if $0 == .off { stopped.fulfill() } }
        await fulfillment(of: [stopped], timeout: 2); observation.cancel()
    }
    private func preparing(_ state: AppLibraryFreshnessState) async {
        let ready = expectation(description: "Replacement waits for retired resources")
        let observation = state.$phase.sink { if $0 == .preparing { ready.fulfill() } }
        await fulfillment(of: [ready], timeout: 2); observation.cancel()
    }
    private func watching(_ state: AppLibraryFreshnessState) async {
        let ready = expectation(description: "Replacement owns the native source")
        let observation = state.$phase.sink { if $0 == .watching { ready.fulfill() } }
        await fulfillment(of: [ready], timeout: 2); observation.cancel()
    }
}
