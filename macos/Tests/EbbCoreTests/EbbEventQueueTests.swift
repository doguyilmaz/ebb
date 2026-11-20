import Foundation
import XCTest
@testable import EbbCore

final class EbbEventQueueTests: XCTestCase {
    func testPendingProgressCoalescesWithoutCrossingAControlEvent() async throws {
        let queue = EbbEventQueue()
        for index in 0..<5000 {
            for name in ["scan.progress", "duplicates.progress", "plan.progress"] {
                try await queue.send(EbbEvent(name: name, data: Data(String(index).utf8)))
            }
        }
        let pending = await queue.snapshot()
        XCTAssertEqual(pending.count, 3); XCTAssertLessThan(pending.bytes, 128)
        try await queue.send(EbbEvent(name: "scan.done", data: Data()))
        try await queue.send(EbbEvent(name: "scan.progress", data: Data("new scan".utf8)))
        await queue.finish()
        var events: [EbbEvent] = []
        while let event = try await queue.next() { events.append(event) }
        XCTAssertEqual(events.map(\.name), ["scan.progress", "duplicates.progress", "plan.progress", "scan.done", "scan.progress"])
        XCTAssertEqual(events.prefix(3).map { String(decoding: $0.data, as: UTF8.self) }, ["4999", "4999", "4999"])
        XCTAssertEqual(events.last?.data, Data("new scan".utf8))
    }

    func testControlEventsWaitForCapacityAndRemainOrdered() async throws {
        let queue = EbbEventQueue(countLimit: 2, byteLimit: 128)
        let events = ["scan.done", "plans.changed", "sync.required"].map { EbbEvent(name: $0, data: Data()) }
        try await queue.send(events[0]); try await queue.send(events[1])
        let pending = Task { try await queue.send(events[2]) }
        await waitForBackpressure(queue)
        let full = await queue.snapshot(); XCTAssertEqual(full.count, 2); XCTAssertTrue(full.senderWaiting)
        let first = try await queue.next(); XCTAssertEqual(first, events[0]); try await pending.value
        await queue.finish()
        let second = try await queue.next(), third = try await queue.next(), end = try await queue.next()
        XCTAssertEqual(second, events[1]); XCTAssertEqual(third, events[2]); XCTAssertNil(end)
    }

    func testTheByteBudgetCanWaitAcrossMoreThanOneConsumption() async throws {
        let queue = EbbEventQueue(countLimit: 64, byteLimit: 10)
        let small = EbbEvent(name: "x", data: Data(repeating: 0, count: 4))
        let large = EbbEvent(name: "y", data: Data(repeating: 1, count: 8))
        try await queue.send(small); try await queue.send(small)
        let pending = Task { try await queue.send(large) }
        await waitForBackpressure(queue)
        _ = try await queue.next()
        let partial = await queue.snapshot(); XCTAssertEqual(partial.bytes, 5); XCTAssertTrue(partial.senderWaiting)
        _ = try await queue.next(); try await pending.value
        let admitted = await queue.snapshot(); XCTAssertEqual(admitted.bytes, 9)
        let event = try await queue.next(); XCTAssertEqual(event, large)
        await queue.cancel()
    }

    func testCancellationReleasesTheWaitingProducerAndBufferedData() async throws {
        let queue = EbbEventQueue(countLimit: 1)
        try await queue.send(EbbEvent(name: "first", data: Data()))
        let pending = Task { try await queue.send(EbbEvent(name: "second", data: Data())) }
        await waitForBackpressure(queue); await queue.cancel()
        do { try await pending.value; XCTFail("Stopped producer was accepted") } catch is CancellationError {}
        let empty = await queue.snapshot(); XCTAssertEqual(empty.count, 0); XCTAssertEqual(empty.bytes, 0)
        do { _ = try await queue.next(); XCTFail("Cancelled queue resumed normally") } catch is CancellationError {}
    }

    func testAReadFailureFollowsAlreadyAcceptedControlEvents() async throws {
        let queue = EbbEventQueue(), event = EbbEvent(name: "plan.done", data: Data())
        try await queue.send(event); await queue.finish(throwing: EbbClientError.invalidResponse)
        let received = try await queue.next(); XCTAssertEqual(received, event)
        do { _ = try await queue.next(); XCTFail("Read failure disappeared") }
        catch { XCTAssertEqual(error as? EbbClientError, .invalidResponse) }
    }

    func testPendingRefreshEventsCoalesceKeepingStrongestWithoutCrossingOtherEvents() async throws {
        let queue = EbbEventQueue()
        try await queue.send([
            EbbEvent(name: "findings.changed", data: Data()),
            EbbEvent(name: "scan.done", data: Data()),
            EbbEvent(name: "history.changed", data: Data()),
            EbbEvent(name: "duplicates.done", data: Data()),
            EbbEvent(name: "plan.done", data: Data()),
            EbbEvent(name: "sync.required", data: Data()),
            EbbEvent(name: "scan.done", data: Data()),
        ])
        await queue.finish()
        var names: [String] = []
        while let event = try await queue.next() { names.append(event.name) }
        XCTAssertEqual(names, ["scan.done", "duplicates.done", "sync.required"])
    }

    private func waitForBackpressure(_ queue: EbbEventQueue) async {
        let deadline = ProcessInfo.processInfo.systemUptime + 5
        while ProcessInfo.processInfo.systemUptime < deadline {
            if await queue.snapshot().senderWaiting { return }
            await Task.yield()
        }
        XCTFail("Owned producer did not reach its bounded queue")
    }
}
