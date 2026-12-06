import Combine
import EbbRuntime
import Foundation
import XCTest
@testable import EbbDesktop

@MainActor
final class AppActivityTests: XCTestCase {
    func testRefreshCoalescesNotificationsAndOnlyPublishesCurrentSnapshot() async throws {
        let (requests, arrivals) = AsyncStream<Void>.makeStream()
        let fixture = SnapshotFixture(arrivals: arrivals)
        let activity = AppActivity(collect: { await fixture.collect() }, center: NotificationCenter())
        XCTAssertTrue(activity.isChecking)
        var iterator = requests.makeAsyncIterator()
        await iterator.next()

        for _ in 0..<20 { activity.scheduleReload() }
        let stale = BrewRunningApplication(path: "/Applications/Closed.app", bundleID: "org.fixture.closed", name: "Closed")
        await fixture.finish(with: [stale])
        await iterator.next()
        XCTAssertTrue(activity.isChecking)
        XCTAssertTrue(activity.runningApplications.isEmpty)

        let ready = expectation(description: "Current snapshot published")
        let observation = activity.$isChecking.dropFirst().sink { checking in
            if !checking { ready.fulfill() }
        }
        defer { observation.cancel(); arrivals.finish() }
        let current = BrewRunningApplication(path: "/Applications/Open.app", bundleID: "org.fixture.open", name: "Open")
        await fixture.finish(with: [current])
        await fulfillment(of: [ready], timeout: 3)
        XCTAssertFalse(activity.isChecking)
        XCTAssertEqual(activity.runningApplications, [current])
        XCTAssertEqual(activity.runningPaths, [try XCTUnwrap(current.path)])
        let count = await fixture.requestCount
        XCTAssertEqual(count, 2)
    }

    private actor SnapshotFixture {
        let arrivals: AsyncStream<Void>.Continuation
        private var pending: CheckedContinuation<[BrewRunningApplication], Never>?
        private(set) var requestCount = 0

        init(arrivals: AsyncStream<Void>.Continuation) { self.arrivals = arrivals }

        func collect() async -> [BrewRunningApplication] {
            await withCheckedContinuation { continuation in
                precondition(pending == nil, "Activity snapshots must not overlap")
                pending = continuation
                requestCount += 1
                arrivals.yield(())
            }
        }

        func finish(with snapshot: [BrewRunningApplication]) {
            let continuation = pending
            pending = nil
            continuation?.resume(returning: snapshot)
        }
    }
}
