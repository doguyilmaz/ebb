import Combine
import EbbCore
import EbbRuntime
import XCTest
@testable import EbbDesktop

@MainActor
final class AppLibraryFreshnessOwnershipTests: XCTestCase {
    func testExplicitStopClearsRetiredScopeDiagnostics() async {
        let source = AppLibraryFeedFixture(omittedPaths: ["/old/missing"])
        let state = AppLibraryFreshnessState(open: { _ in source.feed })
        let issue = ApplicationCatalogueIssue(path: "/old/unavailable", message: "Old scope unavailable")
        let warned = expectation(description: "Old scope warning visible")
        let observation = state.$phase.sink { if $0.needsAttention { warned.fulfill() } }
        let task = Task { await state.observe(paths: ["/old"]) { .incomplete([issue]) } }
        source.continuation.yield(.initial)
        await fulfillment(of: [warned], timeout: 2); observation.cancel()
        XCTAssertEqual(state.omittedPaths, ["/old/missing"]); XCTAssertEqual(state.issues, [issue])
        await state.stop(); task.cancel(); await task.value
        XCTAssertEqual(state.phase, .off)
        XCTAssertTrue(state.omittedPaths.isEmpty)
        XCTAssertTrue(state.issues.isEmpty)
    }

    func testLateStopCompletionCannotTurnTheReplacementWatchOff() async {
        let first = AppLibraryFeedFixture(), second = AppLibraryFeedFixture(omittedPaths: ["/new/missing"])
        let gate = AppLibraryStopGate(), events = AppLibraryLifetimeEvents()
        let old = AppLibraryChangeFeed(changes: first.feed.changes, omittedPaths: [], cancel: first.feed.cancel,
            stop: { await gate.wait(); await first.feed.stop(); await events.record("old-stopped") })
        let state = AppLibraryFreshnessState(open: { paths in
            if paths == ["/old"] { return old }
            await events.record("new-opened"); return second.feed
        })
        let original = Task { await state.observe(paths: ["/old"]) { .updated } }
        await watching(state, omitted: [])
        let stopping = Task { await state.stop() }
        await gate.waitUntilEntered()
        let preparing = expectation(description: "Replacement admitted while old resources drain")
        let admission = state.$phase.sink { if $0 == .preparing { preparing.fulfill() } }
        let replacement = Task { await state.observe(paths: ["/new"]) { .updated } }
        addTeardownBlock { await gate.release(); original.cancel(); replacement.cancel(); await stopping.value; await original.value; await replacement.value; await state.stop() }
        await fulfillment(of: [preparing], timeout: 2); admission.cancel()
        XCTAssertEqual(state.phase, .preparing)
        await gate.release(); await stopping.value; await original.value
        await watching(state, omitted: ["/new/missing"])
        XCTAssertEqual(state.phase, .watching)
        XCTAssertEqual(state.omittedPaths, ["/new/missing"])
        let order = await events.events(); XCTAssertEqual(order, ["old-stopped", "new-opened"])
        let read = expectation(description: "Replacement still receives native invalidations")
        let updated = state.$phase.sink { if $0 == .refreshing { read.fulfill() } }
        second.continuation.yield(.changed)
        await fulfillment(of: [read], timeout: 2); updated.cancel()
        replacement.cancel(); await replacement.value
    }

    func testFailedReplacementDoesNotDisplayDiagnosticsFromThePreviousScope() async {
        let source = AppLibraryFeedFixture(omittedPaths: ["/old/missing"])
        let state = AppLibraryFreshnessState(open: { paths in
            if paths == ["/new"] { throw ApplicationLibraryWatchError.unavailable }
            return source.feed
        })
        let issue = ApplicationCatalogueIssue(path: "/old/unavailable", message: "Old scope unavailable")
        let warned = expectation(description: "Original diagnostics established")
        let observation = state.$phase.sink { if $0.needsAttention { warned.fulfill() } }
        let original = Task { await state.observe(paths: ["/old"]) { .incomplete([issue]) } }
        source.continuation.yield(.initial)
        await fulfillment(of: [warned], timeout: 2); observation.cancel()
        await state.observe(paths: ["/new"]) { .updated }
        await original.value
        XCTAssertTrue(state.phase.needsAttention)
        XCTAssertTrue(state.omittedPaths.isEmpty)
        XCTAssertTrue(state.issues.isEmpty)
        await state.stop()
    }

    private func watching(_ state: AppLibraryFreshnessState, omitted: [String]) async {
        let ready = expectation(description: "Expected watch owns the visible state")
        let observation = state.$phase.sink { if $0 == .watching && state.omittedPaths == omitted { ready.fulfill() } }
        await fulfillment(of: [ready], timeout: 2); observation.cancel()
    }
}
