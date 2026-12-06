import EbbCore
import EbbRuntime
import XCTest
@testable import EbbDesktop

@MainActor
final class MaintenanceStateTests: XCTestCase {
    private func store(state: MaintenanceState, demo: Bool = false) -> EbbStore {
        let store = EbbStore(maintenanceState: state)
        store.status = Status(version: "0.8.0", scan: ScanState(running: false), defaultRoot: "/scan", fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: demo)
        return store
    }

    func testCompletedRefreshExplainsRegenerationWithoutClaimingTheProblemIsFixed() async {
        let state = MaintenanceState(operation: { _ in })
        let store = store(state: state)
        await store.refreshFinderPreviews()
        guard case .completed = state.phase else { return XCTFail("The acknowledged request should complete") }
        XCTAssertTrue(state.phase.message.contains("recreates previews"))
        XCTAssertNil(store.busyAction)
        XCTAssertNil(store.error)
    }

    func testCancellationRetainsInlineResultAndReleasesTheWorkspace() async {
        let started = expectation(description: "owned maintenance began")
        let state = MaintenanceState(operation: { _ in
            started.fulfill()
            try await Task.sleep(nanoseconds: 10_000_000_000)
        })
        let store = store(state: state)
        let task = Task { await store.refreshFinderPreviews() }
        await fulfillment(of: [started], timeout: 2)
        XCTAssertTrue(store.working)
        XCTAssertEqual(state.phase, .running)
        state.requestStop()
        XCTAssertEqual(state.phase, .stopping)
        await task.value
        XCTAssertEqual(state.phase, .stopped)
        XCTAssertNil(store.error)
        XCTAssertFalse(store.working)
    }

    func testWindowShutdownCancelsAndWaitsForOwnedMaintenance() async {
        let started = expectation(description: "maintenance began")
        let stopped = expectation(description: "maintenance exited")
        let state = MaintenanceState(operation: { _ in
            started.fulfill()
            defer { stopped.fulfill() }
            try await Task.sleep(nanoseconds: 10_000_000_000)
        })
        let store = store(state: state)
        let task = Task { await store.refreshFinderPreviews() }
        await fulfillment(of: [started], timeout: 2)
        await store.stop()
        await fulfillment(of: [stopped], timeout: 1)
        await task.value
        XCTAssertEqual(state.phase, .stopped)
        XCTAssertNil(store.busyAction)
    }

    func testDemoUnknownStatusAndBusyWorkspaceCannotStartMaintenance() async {
        let state = MaintenanceState(operation: { _ in XCTFail("No operation should run") })
        let store = store(state: state, demo: true)
        await store.refreshFinderPreviews()
        store.status = nil
        await store.refreshFinderPreviews()
        let busy = self.store(state: state)
        busy.busyAction = "Starting scan…"
        await busy.refreshFinderPreviews()
        XCTAssertEqual(state.phase, .idle)
        XCTAssertEqual(busy.busyAction, "Starting scan…")
    }

    func testFailureStaysInlineAndTheTaskRemainsAvailableForRetry() async {
        let state = MaintenanceState(operation: { _ in throw MaintenanceError.failed(7) })
        let store = store(state: state)
        await store.refreshFinderPreviews()
        guard case .failed = state.phase else { return XCTFail("Failure must not become completion") }
        XCTAssertNil(store.error)
        XCTAssertFalse(store.working)
        await store.refreshFinderPreviews()
        guard case .failed = state.phase else { return XCTFail("The failed task should be retryable") }
        XCTAssertFalse(state.phase.isRunning)
    }

    func testQuickActionOpensMaintenanceWithoutStartingAnything() {
        let state = MaintenanceState(operation: { _ in XCTFail("Navigation must not perform maintenance") })
        let store = store(state: state)
        WorkspaceQuickAction.maintenance.perform(in: store)
        XCTAssertEqual(store.section, .maintenance)
        XCTAssertEqual(state.phase, .idle)
    }
    func testLateMaintenanceCompletionKeepsANewerWorkspaceAction() async {
        let gate = ReviewResponseGate(endpoint: "maintenance")
        let state = MaintenanceState(operation: { _ in await gate.pause("maintenance") })
        let store = store(state: state)
        let task = Task { await store.refreshFinderPreviews() }
        await gate.waitUntilHeld()
        store.busyAction = "Starting another workspace action…"
        await gate.release(); await task.value
        XCTAssertEqual(store.busyAction, "Starting another workspace action…", "A retired task must not erase another action's status")
    }

}
