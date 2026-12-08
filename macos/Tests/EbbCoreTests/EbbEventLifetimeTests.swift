import Foundation
import XCTest
@testable import EbbCore

@MainActor
final class EbbEventLifetimeTests: XCTestCase {
    func testReleasingAnUnconsumedStreamCancelsItsActualURLSessionRequest() async throws {
        let started = expectation(description: "HTTP request started"), stopped = expectation(description: "HTTP request stopped")
        let (client, session) = try makeClient(started: started, stopped: stopped)
        defer { session.invalidateAndCancel(); EventStreamURLProtocol.configure(started: nil, stopped: nil) }
        var stream: EbbEventStream? = try await client.events()
        weak let released = stream
        await fulfillment(of: [started], timeout: 3)
        stream = nil
        XCTAssertNil(released)
        released?.cancel()
        await fulfillment(of: [stopped], timeout: 3)
    }

    func testReleasingTheIteratorStopsTheRequestEvenWhenTheStreamIsRetained() async throws {
        let started = expectation(description: "HTTP request started"), stopped = expectation(description: "HTTP request stopped")
        let (client, session) = try makeClient(started: started, stopped: stopped)
        defer { session.invalidateAndCancel(); EventStreamURLProtocol.configure(started: nil, stopped: nil) }
        let stream = try await client.events()
        var iterator: EbbEventIterator? = stream.makeAsyncIterator()
        let hello = try await iterator?.next(); XCTAssertEqual(hello?.name, "hello")
        weak let released = iterator; iterator = nil
        XCTAssertNil(released); await fulfillment(of: [started, stopped], timeout: 3)
        let ended = try? await stream.next(); XCTAssertNil(ended)
    }

    func testCancellingAConsumerWaitingForTheNextByteStopsTheHTTPRequest() async throws {
        let started = expectation(description: "HTTP request started"), stopped = expectation(description: "HTTP request stopped")
        let hello = expectation(description: "Consumer received hello")
        let (client, session) = try makeClient(started: started, stopped: stopped)
        defer { session.invalidateAndCancel(); EventStreamURLProtocol.configure(started: nil, stopped: nil) }
        let stream = try await client.events()
        let consumer = Task { for try await event in stream { if event.name == "hello" { hello.fulfill() } } }
        await fulfillment(of: [started, hello], timeout: 3)
        consumer.cancel()
        do { try await consumer.value; XCTFail("Cancelled consumer returned normally") } catch is CancellationError {}
        await fulfillment(of: [stopped], timeout: 3)
    }

    func testReleasingTheStreamAlsoReleasesABackpressuredProducer() async throws {
        let stopped = expectation(description: "Bounded producer stopped"), queue = EbbEventQueue(countLimit: 1)
        var stream: EbbEventStream? = EbbEventStream(queue: queue) { queue in
            defer { stopped.fulfill() }
            for _ in 0..<100 { try await queue.send(EbbEvent(name: "plans.changed", data: Data())) }
        }
        let deadline = ProcessInfo.processInfo.systemUptime + 3
        while !(await queue.snapshot().senderWaiting) && ProcessInfo.processInfo.systemUptime < deadline { await Task.yield() }
        let blocked = await queue.snapshot(); XCTAssertTrue(blocked.senderWaiting); XCTAssertEqual(blocked.count, 1)
        weak let released = stream; stream = nil
        XCTAssertNil(released); released?.cancel()
        await fulfillment(of: [stopped], timeout: 3)
        let empty = await queue.snapshot(); XCTAssertEqual(empty.count, 0)
    }

    func testCloseJoinsTheProducerAfterReleasingBackpressure() async throws {
        let productionExited = expectation(description: "Producer exited")
        let queue = EbbEventQueue(countLimit: 1)
        let sending = expectation(description: "Producer reached queue limit")
        let stream = EbbEventStream(queue: queue) { queue in
            defer { productionExited.fulfill() }
            try await queue.send(EbbEvent(name: "hello", data: Data()))
            sending.fulfill()
            try await queue.send(EbbEvent(name: "plans.changed", data: Data()))
        }
        await fulfillment(of: [sending], timeout: 3)
        await stream.close()
        await fulfillment(of: [productionExited], timeout: 0)
        let empty = await queue.snapshot()
        XCTAssertEqual(empty.count, 0)
        XCTAssertFalse(empty.senderWaiting)
    }

    private func makeClient(started: XCTestExpectation, stopped: XCTestExpectation) throws -> (EbbClient, URLSession) {
        EventStreamURLProtocol.configure(started: { started.fulfill() }, stopped: { stopped.fulfill() })
        let configuration = URLSessionConfiguration.ephemeral; configuration.protocolClasses = [EventStreamURLProtocol.self]
        let session = URLSession(configuration: configuration)
        return (try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: "owned-stream-fixture", session: session), session)
    }
}
