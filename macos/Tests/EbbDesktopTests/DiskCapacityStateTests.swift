import Combine
import EbbCore
import XCTest
@testable import EbbDesktop

@MainActor
final class DiskCapacityStateTests: XCTestCase {
    private let snapshot = Meta(id: "scan", time: "2026-11-15T12:00:00Z", root: "/owned")
    private func reading(_ free: UInt64 = 40) -> VolumeCapacity {
        VolumeCapacity(scanId: snapshot.id, root: snapshot.root, checkedAt: "2026-11-16T12:00:00Z", capacity: 100, used: 100-free, free: free)
    }

    func testFreshReadAndFailureDoNotAlterTheStoredScan() async {
        let state = DiskCapacityState()
        await state.refresh(snapshot: snapshot) { self.reading() }
        XCTAssertEqual(state.current(for: snapshot)?.free, 40)
        XCTAssertEqual(snapshot.free, 0)
        await state.refresh(snapshot: snapshot) { throw URLError(.cannotConnectToHost) }
        XCTAssertNil(state.current(for: snapshot), "Unavailable readings must return to explicit scan-time presentation")
    }

    func testWrongScopeInvalidTimestampAndInconsistentCountersAreRejected() async {
        let state = DiskCapacityState()
        for invalid in [
            VolumeCapacity(scanId: "older", root: snapshot.root, checkedAt: "2026-11-16T12:00:00Z", capacity: 100, used: 60, free: 40),
            VolumeCapacity(scanId: snapshot.id, root: "/other-volume", checkedAt: "2026-11-16T12:00:00Z", capacity: 100, used: 60, free: 40),
            VolumeCapacity(scanId: snapshot.id, root: snapshot.root, checkedAt: "invalid", capacity: 100, used: 60, free: 40),
            VolumeCapacity(scanId: snapshot.id, root: snapshot.root, checkedAt: "2026-11-16T12:00:00Z", capacity: 100, used: 60, free: 140),
            VolumeCapacity(scanId: snapshot.id, root: snapshot.root, checkedAt: "2026-11-16T12:00:00Z", capacity: 100, used: 90, free: 40)
        ] {
            await state.refresh(snapshot: snapshot) { invalid }
            XCTAssertNil(state.reading)
        }
    }

    func testNewerRefreshWinsOverLateOldResult() async {
        let state = DiskCapacityState(), entered = expectation(description: "Old read admitted")
        var release: CheckedContinuation<VolumeCapacity, Never>?
        let old = Task { await state.refresh(snapshot: snapshot) {
            await withCheckedContinuation { release = $0; entered.fulfill() }
        } }
        await fulfillment(of: [entered], timeout: 1)
        await state.refresh(snapshot: snapshot) { self.reading(50) }
        release?.resume(returning: reading(20)); await old.value
        XCTAssertEqual(state.reading?.free, 50)
    }

    func testInvalidationRejectsLateResultAndCancellationDoesNotPublish() async {
        for cancel in [false, true] {
            let state = DiskCapacityState(), entered = expectation(description: "Read admitted")
            var release: CheckedContinuation<VolumeCapacity, Never>?
            let task = Task { await state.refresh(snapshot: snapshot) {
                await withCheckedContinuation { release = $0; entered.fulfill() }
            } }
            await fulfillment(of: [entered], timeout: 1)
            if cancel { task.cancel() } else { state.invalidate() }
            release?.resume(returning: reading()); await task.value
            XCTAssertNil(state.reading)
        }
    }

    func testCapacityTicksDoNotPublishTheWholeWorkspaceAndDisconnectClearsThem() async throws {
        let store = try OverviewFixture.store(), snapshot = try XCTUnwrap(store.status?.last)
        var notifications = 0
        let subscription = store.objectWillChange.sink { notifications += 1 }
        await store.capacityState.refresh(snapshot: snapshot) {
            VolumeCapacity(scanId: snapshot.id, root: snapshot.root, checkedAt: "2026-11-16T12:00:00Z", capacity: 100, used: 60, free: 40)
        }
        XCTAssertEqual(notifications, 0)
        XCTAssertNotNil(store.capacityState.reading)
        store.connection = .opening
        XCTAssertNil(store.capacityState.reading)
        withExtendedLifetime(subscription) {}
    }
}
