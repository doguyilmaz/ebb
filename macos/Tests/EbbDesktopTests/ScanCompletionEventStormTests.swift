import EbbCore
import Foundation
import Testing
@testable import EbbDesktop

private actor EventStormTransport {
    static let shared = EventStormTransport()

    private struct Entry {
        var requests: [String] = []
        var status = Data()
        var write: (@Sendable (Data) -> Void)?
        var sentinels = 0
        var holdPath: String?
        var release: CheckedContinuation<Void, Never>?
    }

    private var entries: [String: Entry] = [:]

    func register(_ token: String, status: Data) { entries[token] = Entry(status: status) }

    func unregister(_ token: String) {
        entries.removeValue(forKey: token)?.release?.resume()
    }

    func setStatus(_ token: String, _ status: Status) throws { entries[token]?.status = try JSONEncoder().encode(status) }
    func resetRequests(_ token: String) { entries[token]?.requests.removeAll() }
    func requests(_ token: String) -> [String] { entries[token]?.requests ?? [] }

    func attach(_ token: String, write: @escaping @Sendable (Data) -> Void) {
        entries[token]?.write = write
    }

    func hasStream(_ token: String) -> Bool { entries[token]?.write != nil }

    func emit(_ token: String, _ names: [String]) async throws {
        for name in names {
            entries[token]?.write?(Data("event: \(name)\ndata: {}\n\n".utf8))
            try await Task.sleep(nanoseconds: 1_000_000)
        }
    }

    func reachedSentinel(_ token: String, count: Int) -> Bool { (entries[token]?.sentinels ?? 0) >= count }

    func hold(_ token: String, path: String) { entries[token]?.holdPath = path }

    func isHeld(_ token: String) -> Bool { entries[token]?.release != nil }

    func release(_ token: String) {
        entries[token]?.release?.resume()
        entries[token]?.release = nil
    }

    func respond(_ request: URLRequest) async -> (Int, Data) {
        let token = String((request.value(forHTTPHeaderField: "Authorization") ?? "").dropFirst(7))
        guard let path = request.url?.path, entries[token] != nil else { return (404, Data("{}".utf8)) }
        if entries[token]?.holdPath == path {
            entries[token]?.holdPath = nil
            await withCheckedContinuation { entries[token]?.release = $0 }
        }
        guard let entry = entries[token] else { return (404, Data("{}".utf8)) }
        if path == "/api/v1/duplicates" {
            entries[token]?.sentinels += 1
            return (200, Data(#"{"running":false,"stopped":false}"#.utf8))
        }
        entries[token]?.requests.append(path)
        let body: String
        switch path {
        case "/api/v1/status": return (200, entry.status)
        case "/api/v1/reviews": body = #"{"reviews":[]}"#
        case "/api/v1/volume": body = #"{"capacity":1000,"used":500,"free":500,"scanned":100,"fullDiskAccess":true}"#
        case "/api/v1/findings": body = #"{"findings":[],"reclaimable":0}"#
        case "/api/v1/ages": body = #"{"path":"/SampleDisk","buckets":[]}"#
        case "/api/v1/presets": body = "[]"
        case "/api/v1/tree": body = #"{"path":"/SampleDisk","root":{"id":0,"name":"SampleDisk","kind":0,"alloc":100,"unique":100,"files":1}}"#
        case "/api/v1/volume/current": body = #"{"scanId":"scan-2","root":"/SampleDisk","checkedAt":"2026-11-20T12:00:00Z","capacity":1000,"used":500,"free":500}"#
        default: return (404, Data("{}".utf8))
        }
        return (200, Data(body.utf8))
    }
}

private final class EventStormURLProtocol: URLProtocol {
    private var responseTask: Task<Void, Never>?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let request = request
        guard let url = request.url else { return }
        nonisolated(unsafe) let proto = self
        let client = client
        if url.path == "/api/v1/events" {
            let token = String((request.value(forHTTPHeaderField: "Authorization") ?? "").dropFirst(7))
            client?.urlProtocol(proto, didReceive: HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "text/event-stream"])!, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(proto, didLoad: Data("event: hello\ndata: {}\n\n".utf8))
            responseTask = Task { await EventStormTransport.shared.attach(token) { client?.urlProtocol(proto, didLoad: $0) } }
            return
        }
        responseTask = Task {
            let (status, data) = await EventStormTransport.shared.respond(request)
            guard !Task.isCancelled else { return }
            client?.urlProtocol(proto, didReceive: HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(proto, didLoad: data)
            client?.urlProtocolDidFinishLoading(proto)
        }
    }

    override func stopLoading() { responseTask?.cancel() }
}

private struct StormTimeout: Error, CustomStringConvertible {
    let description: String
}

private actor StormFlag {
    private var open = false
    func signal() { open = true }
    var isOpen: Bool { open }
}

@MainActor
struct ScanCompletionEventStormTests {
    private let transport = EventStormTransport.shared

    // Parallel rendering tests can occupy the main actor before the store gets to run.
    // Count polling attempts so a single scheduling delay cannot exhaust the wait.
    private func eventually(_ label: String, _ ready: () async -> Bool) async throws {
        for _ in 0..<3_000 {
            if await ready() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        guard await ready() else { throw StormTimeout(description: "\(label) timed out") }
    }

    private func bounded(_ label: String, _ operation: @escaping @MainActor () async -> Void) async throws {
        let flag = StormFlag()
        let running = Task { @MainActor in
            await operation()
            await flag.signal()
        }
        do {
            try await eventually(label) { await flag.isOpen }
        } catch {
            running.cancel()
            throw error
        }
    }

    private func waitForStream(_ token: String) async throws {
        try await eventually("event stream") { await transport.hasStream(token) }
    }

    private func waitForSentinel(_ token: String, count: Int) async throws {
        try await eventually("sentinel \(count)") { await transport.reachedSentinel(token, count: count) }
    }

    private func waitUntilHeld(_ token: String) async throws {
        try await eventually("held refresh") { await transport.isHeld(token) }
    }

    private func status(_ id: String, running: Bool = false, connection: Bool = false) -> Status {
        Status(
            version: "0.8.97",
            scan: ScanState(running: running),
            last: Meta(id: id, time: "2026-11-20T12:00:00Z", root: "/SampleDisk"),
            defaultRoot: "/SampleDisk",
            fullDiskAccess: true,
            access: Access(kind: "app"),
            askAvailable: false,
            sandboxed: true,
            connection: connection
                ? ConnectionSnapshot(capabilities: ["review-lifecycle-v1", "current-volume-capacity-v1"], duplicates: DuplicateActivity(running: false))
                : nil
        )
    }

    private func fixture(_ body: (EbbStore, String) async throws -> Void) async throws {
        let token = "event-storm-" + UUID().uuidString
        await transport.register(token, status: try JSONEncoder().encode(status("scan-1", running: true, connection: true)))
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [EventStormURLProtocol.self]
        let session = URLSession(configuration: config)
        let client = try EbbClient(baseURL: #require(URL(string: "http://127.0.0.1:47439/api/v1")), token: token, session: session)
        let store = EbbStore(connectionProvider: { client })
        store.section = .overview
        store.connectionPollNanoseconds = 600_000_000_000
        var failure: Error?
        do {
            try await bounded("connection") { await store.connect() }
            try await bounded("review refresh") { await store.reviewRefreshTask?.value }
            try await waitForStream(token)
            await transport.resetRequests(token)
            try await body(store, token)
        } catch { failure = error }
        await transport.release(token)
        await store.stop()
        session.invalidateAndCancel()
        await transport.unregister(token)
        if let failure { throw failure }
    }

    private func checkRefreshes(_ token: String, times: Int) async {
        let requests = Dictionary(grouping: await transport.requests(token), by: { $0 }).mapValues(\.count)
        let reads = ["status", "reviews", "volume", "findings", "ages", "presets", "tree", "volume/current"]
        #expect(requests == Dictionary(uniqueKeysWithValues: reads.map { ("/api/v1/" + $0, times) }))
    }

    @Test func scanCompletionBurstTriggersOneRefresh() async throws {
        try await fixture { store, token in
            store.progress = Progress(files: 42)
            try await transport.setStatus(token, status("scan-2"))
            async let done: Void = try waitForSentinel(token, count: 1)
            try await transport.emit(token, ["scan.done", "findings.changed", "history.changed", "duplicates.done"])
            try await done
            try await bounded("review refresh") { await store.reviewRefreshTask?.value }

            #expect(store.progress == nil)
            #expect(store.status?.last?.id == "scan-2")
            await checkRefreshes(token, times: 1)
        }
    }

    @Test func mergedBurstKeepsEachEventsSideEffects() async throws {
        try await fixture { store, token in
            store.progress = Progress(files: 42)
            try await transport.setStatus(token, status("scan-2", running: true))
            async let scanDone: Void = try waitForSentinel(token, count: 1)
            try await transport.emit(token, ["findings.changed", "scan.done", "history.changed", "duplicates.done"])
            try await scanDone
            try await bounded("review refresh") { await store.reviewRefreshTask?.value }
            #expect(store.progress == nil)
            await checkRefreshes(token, times: 1)

            store.progress = Progress(files: 7)
            store.liveOperations.duplicates = DuplicateProgress(phase: "hashing", done: 3, total: 10)
            await transport.resetRequests(token)
            async let resynced: Void = try waitForSentinel(token, count: 3)
            try await transport.emit(token, ["findings.changed", "sync.required", "history.changed", "duplicates.done"])
            try await resynced
            try await bounded("review refresh") { await store.reviewRefreshTask?.value }
            #expect(store.progress == nil)
            #expect(store.liveOperations.duplicates == nil)
            await checkRefreshes(token, times: 1)
        }
    }

    @Test func eventDuringRefreshTriggersOneFollowUpRefresh() async throws {
        try await fixture { store, token in
            try await transport.setStatus(token, status("scan-2"))
            await transport.hold(token, path: "/api/v1/findings")
            try await transport.emit(token, ["scan.done"])
            try await waitUntilHeld(token)

            try await transport.setStatus(token, status("scan-3"))
            async let done: Void = try waitForSentinel(token, count: 1)
            try await transport.emit(token, ["findings.changed", "history.changed", "duplicates.done"])
            await transport.release(token)
            try await done
            try await bounded("review refresh") { await store.reviewRefreshTask?.value }

            #expect(store.status?.last?.id == "scan-3")
            await checkRefreshes(token, times: 2)
        }
    }
}
