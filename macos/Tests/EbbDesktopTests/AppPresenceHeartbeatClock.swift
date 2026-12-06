import Foundation
import XCTest

actor AppPresenceHeartbeatClock {
    private var waits: [UUID: CheckedContinuation<Void, Error>] = [:]
    private var count = 0
    private var observers: [(Int, XCTestExpectation)] = []
    func expectWait(_ count: Int, _ expectation: XCTestExpectation) {
        if self.count >= count { expectation.fulfill() } else { observers.append((count, expectation)) }
    }
    func wait() async throws {
        try Task.checkCancellation()
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                waits[id] = continuation; count += 1
                let ready = observers.filter { count >= $0.0 }; observers.removeAll { count >= $0.0 }
                ready.forEach { $0.1.fulfill() }
            }
        } onCancel: { Task { await self.cancel(id) } }
    }
    func tick() { let values = waits; waits = [:]; values.values.forEach { $0.resume() } }
    func releaseAll() { let values = waits; waits = [:]; values.values.forEach { $0.resume(throwing: CancellationError()) } }
    private func cancel(_ id: UUID) { waits.removeValue(forKey: id)?.resume(throwing: CancellationError()) }
}
