import EbbCore
import Foundation
import Testing
@testable import EbbDesktop

private actor EventStormTransport {
    static let shared = EventStormTransport()

    private struct Entry {
        var requests: [String] = []
        var statusData = Data()
        var sseWriter: (@Sendable (Data) -> Void)?
        var sseReadyContinuation: CheckedContinuation<Void, Never>?
        var sentinelCount = 0
        var sentinelWaiters: [(target: Int, continuation: CheckedContinuation<Void, Never>)] = []
        var recording = false
        var holdPath: String?
        var heldContinuation: CheckedContinuation<Void, Never>?
        var releaseContinuation: CheckedContinuation<Void, Never>?
        var holdTriggered = false
    }

    private var entries: [String: Entry] = [:]

    func register(_ token: String, statusData: Data) {
        entries[token] = Entry(statusData: statusData)
    }

    func unregister(_ token: String) {
        entries[token]?.sseReadyContinuation?.resume()
        for waiter in entries[token]?.sentinelWaiters ?? [] { waiter.continuation.resume() }
        entries[token]?.heldContinuation?.resume()
        entries[token]?.releaseContinuation?.resume()
        entries[token] = nil
    }

    func updateStatus(_ token: String, statusData: Data) {
        entries[token]?.statusData = statusData
    }

    func startRecording(_ token: String) {
        entries[token]?.requests.removeAll()
        entries[token]?.recording = true
    }

    func requests(_ token: String) -> [String] {
        entries[token]?.requests ?? []
    }

    func attachSSE(_ token: String, writer: @escaping @Sendable (Data) -> Void) {
        entries[token]?.sseWriter = writer
        if let cont = entries[token]?.sseReadyContinuation {
            entries[token]?.sseReadyContinuation = nil
            cont.resume()
        }
    }

    func waitForSSE(_ token: String) async {
        if entries[token]?.sseWriter != nil { return }
        await withCheckedContinuation { cont in
            entries[token]?.sseReadyContinuation = cont
        }
    }

    func emitSSE(_ token: String, payload: String) {
        entries[token]?.sseWriter?(Data(payload.utf8))
    }

    func waitForSentinel(_ token: String, count: Int = 1) async {
        if (entries[token]?.sentinelCount ?? 0) >= count { return }
        await withCheckedContinuation { cont in
            entries[token]?.sentinelWaiters.append((count, cont))
        }
    }

    func armHold(_ token: String, path: String) {
        entries[token]?.holdPath = path
        entries[token]?.holdTriggered = false
    }

    func waitUntilHeld(_ token: String) async {
        if entries[token]?.holdTriggered == true { return }
        await withCheckedContinuation { cont in
            entries[token]?.heldContinuation = cont
        }
    }

    func releaseHold(_ token: String) {
        entries[token]?.holdPath = nil
        if let cont = entries[token]?.releaseContinuation {
            entries[token]?.releaseContinuation = nil
            cont.resume()
        }
    }

    func respond(_ request: URLRequest) async -> (Int, Data) {
        let token = String((request.value(forHTTPHeaderField: "Authorization") ?? "").dropFirst(7))
        guard let url = request.url, entries[token] != nil else {
            return (404, Data(#"{"error":"missing fixture"}"#.utf8))
        }
        let path = url.path
        if entries[token]?.holdPath == path {
            entries[token]?.holdPath = nil
            entries[token]?.holdTriggered = true
            if let cont = entries[token]?.heldContinuation {
                entries[token]?.heldContinuation = nil
                cont.resume()
            }
            await withCheckedContinuation { cont in
                entries[token]?.releaseContinuation = cont
            }
        }
        guard let entry = entries[token] else {
            return (404, Data(#"{"error":"missing fixture"}"#.utf8))
        }
        if path == "/api/v1/duplicates" {
            let nextCount = entry.sentinelCount + 1
            entries[token]?.sentinelCount = nextCount
            let waiters = entries[token]?.sentinelWaiters ?? []
            entries[token]?.sentinelWaiters = waiters.filter { $0.target > nextCount }
            for waiter in waiters where waiter.target <= nextCount {
                waiter.continuation.resume()
            }
            return (200, Data(#"{"running":false,"stopped":false}"#.utf8))
        }
        if entry.recording {
            entries[token]?.requests.append(path)
        }
        switch path {
        case "/api/v1/status":
            return (200, entry.statusData)
        case "/api/v1/reviews":
            return (200, Data(#"{"reviews":[]}"#.utf8))
        case "/api/v1/volume":
            return (200, Data(#"{"capacity":1000,"used":500,"free":500,"scanned":100,"fullDiskAccess":true}"#.utf8))
        case "/api/v1/findings":
            return (200, Data(#"{"findings":[],"reclaimable":0}"#.utf8))
        case "/api/v1/ages":
            return (200, Data(#"{"path":"/SampleDisk","buckets":[]}"#.utf8))
        case "/api/v1/presets":
            return (200, Data(#"[]"#.utf8))
        case "/api/v1/history/diff":
            return (200, Data(#"{"to":{"id":"scan-2","time":"2026-11-20T12:00:00Z","root":"/SampleDisk"},"changes":[]}"#.utf8))
        case "/api/v1/tree":
            return (200, Data(#"{"path":"/SampleDisk","root":{"id":0,"name":"SampleDisk","kind":0,"alloc":100,"unique":100,"files":1}}"#.utf8))
        case "/api/v1/volume/current":
            return (200, Data(#"{"scanId":"scan-2","root":"/SampleDisk","checkedAt":"2026-11-20T12:00:00Z","capacity":1000,"used":500,"free":500}"#.utf8))
        default:
            return (404, Data(#"{"error":"unexpected path"}"#.utf8))
        }
    }
}

private final class EventStormURLProtocol: URLProtocol {
    private var responseTask: Task<Void, Never>?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let snapshot = request
        guard let url = snapshot.url else { return }
        nonisolated(unsafe) let proto = self
        let protoClient = client
        if url.path == "/api/v1/events" {
            let token = String((snapshot.value(forHTTPHeaderField: "Authorization") ?? "").dropFirst(7))
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "text/event-stream"])!
            protoClient?.urlProtocol(proto, didReceive: response, cacheStoragePolicy: .notAllowed)
            protoClient?.urlProtocol(proto, didLoad: Data("event: hello\ndata: {}\n\n".utf8))
            let writer: @Sendable (Data) -> Void = { data in
                protoClient?.urlProtocol(proto, didLoad: data)
            }
            responseTask = Task { await EventStormTransport.shared.attachSSE(token, writer: writer) }
            return
        }
        responseTask = Task {
            let (status, data) = await EventStormTransport.shared.respond(snapshot)
            guard !Task.isCancelled else { return }
            let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
            protoClient?.urlProtocol(proto, didReceive: response, cacheStoragePolicy: .notAllowed)
            protoClient?.urlProtocol(proto, didLoad: data)
            protoClient?.urlProtocolDidFinishLoading(proto)
        }
    }

    override func stopLoading() { responseTask?.cancel() }
}

@MainActor
struct ScanCompletionEventStormTests {
    private func makeStatus(id: String, time: String, running: Bool, withConnection: Bool = false) -> Status {
        Status(
            version: "0.8.97",
            scan: ScanState(running: running),
            last: Meta(id: id, time: time, root: "/SampleDisk"),
            defaultRoot: "/SampleDisk",
            fullDiskAccess: true,
            access: Access(kind: "app"),
            askAvailable: false,
            sandboxed: true,
            connection: withConnection
                ? ConnectionSnapshot(
                    capabilities: ["review-lifecycle-v1", "current-volume-capacity-v1"],
                    duplicates: DuplicateActivity(running: false)
                )
                : nil
        )
    }

    private func fixture(_ body: (EbbStore, String) async throws -> Void) async throws {
        let token = "event-storm-" + UUID().uuidString
        let initialStatus = makeStatus(id: "scan-1", time: "2026-11-20T11:00:00Z", running: true, withConnection: true)
        await EventStormTransport.shared.register(token, statusData: try JSONEncoder().encode(initialStatus))
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [EventStormURLProtocol.self]
        let session = URLSession(configuration: config)
        let client = try EbbClient(baseURL: #require(URL(string: "http://127.0.0.1:47439/api/v1")), token: token, session: session)
        let store = EbbStore(connectionProvider: { client })
        store.section = .overview
        await store.connect()
        await store.reviewRefreshTask?.value
        await EventStormTransport.shared.waitForSSE(token)
        do {
            try await body(store, token)
        } catch {
            await store.stop()
            session.invalidateAndCancel()
            await EventStormTransport.shared.unregister(token)
            throw error
        }
        await store.stop()
        session.invalidateAndCancel()
        await EventStormTransport.shared.unregister(token)
    }

    @Test func backToBackScanCompletionEventsTriggerOneRefresh() async throws {
        try await fixture { store, token in
            store.progress = Progress(files: 42)
            let doneStatus = makeStatus(id: "scan-2", time: "2026-11-20T12:00:00Z", running: false)
            await EventStormTransport.shared.updateStatus(token, statusData: try JSONEncoder().encode(doneStatus))
            await EventStormTransport.shared.startRecording(token)

            let burst =
                "event: scan.done\ndata: {\"id\":\"scan-2\",\"time\":\"2026-11-20T12:00:00Z\",\"root\":\"/SampleDisk\"}\n\n" +
                "event: findings.changed\ndata: {}\n\n" +
                "event: history.changed\ndata: {}\n\n" +
                "event: duplicates.done\ndata: {}\n\n"
            async let sentinelDone: Void = EventStormTransport.shared.waitForSentinel(token)
            await EventStormTransport.shared.emitSSE(token, payload: burst)
            await sentinelDone
            await store.reviewRefreshTask?.value

            let recorded = await EventStormTransport.shared.requests(token)
            let counts = Dictionary(grouping: recorded, by: { $0 }).mapValues(\.count)

            #expect(store.progress == nil)
            #expect(store.status?.last?.id == "scan-2")
            #expect(counts["/api/v1/status"] == 1)
            #expect(counts["/api/v1/volume"] == 1)
            #expect(counts["/api/v1/findings"] == 1)
            #expect(counts["/api/v1/ages"] == 1)
            #expect(counts["/api/v1/presets"] == 1)
            #expect(counts["/api/v1/history/diff"] == 1)
            #expect(counts["/api/v1/tree"] == 1)
            #expect(counts["/api/v1/volume/current"] == 1)
            #expect(counts["/api/v1/reviews"] == 1)
            #expect(recorded.count == 9)
        }
    }

    @Test func burstPreservesDistinctSideEffectsRegardlessOfEventOrder() async throws {
        try await fixture { store, token in
            store.progress = Progress(files: 42)
            let runningStatus = makeStatus(id: "scan-2", time: "2026-11-20T12:00:00Z", running: true)
            await EventStormTransport.shared.updateStatus(token, statusData: try JSONEncoder().encode(runningStatus))
            await EventStormTransport.shared.startRecording(token)

            let scanBurst =
                "event: findings.changed\ndata: {}\n\n" +
                "event: scan.done\ndata: {}\n\n" +
                "event: history.changed\ndata: {}\n\n" +
                "event: duplicates.done\ndata: {}\n\n"
            async let firstSentinel: Void = EventStormTransport.shared.waitForSentinel(token, count: 1)
            await EventStormTransport.shared.emitSSE(token, payload: scanBurst)
            await firstSentinel
            await store.reviewRefreshTask?.value

            #expect(store.progress == nil)
            #expect(await EventStormTransport.shared.requests(token).count == 9)

            store.progress = Progress(files: 7)
            store.liveOperations.duplicates = DuplicateProgress(phase: "hashing", done: 3, total: 10)
            await EventStormTransport.shared.startRecording(token)

            let resyncBurst =
                "event: findings.changed\ndata: {}\n\n" +
                "event: sync.required\ndata: {}\n\n" +
                "event: history.changed\ndata: {}\n\n" +
                "event: duplicates.done\ndata: {}\n\n"
            async let secondSentinel: Void = EventStormTransport.shared.waitForSentinel(token, count: 3)
            await EventStormTransport.shared.emitSSE(token, payload: resyncBurst)
            await secondSentinel
            await store.reviewRefreshTask?.value

            #expect(store.progress == nil)
            #expect(store.liveOperations.duplicates == nil)
            #expect(await EventStormTransport.shared.requests(token).count == 9)
        }
    }

    @Test func eventArrivingMidRefreshTriggersOneFollowUpRefreshWithNewerState() async throws {
        try await fixture { store, token in
            let scan2 = makeStatus(id: "scan-2", time: "2026-11-20T12:00:00Z", running: false)
            let scan3 = makeStatus(id: "scan-3", time: "2026-11-20T12:05:00Z", running: false)
            await EventStormTransport.shared.updateStatus(token, statusData: try JSONEncoder().encode(scan2))
            await EventStormTransport.shared.startRecording(token)
            await EventStormTransport.shared.armHold(token, path: "/api/v1/findings")

            async let held: Void = EventStormTransport.shared.waitUntilHeld(token)
            await EventStormTransport.shared.emitSSE(token, payload: "event: scan.done\ndata: {}\n\n")
            await held

            await EventStormTransport.shared.updateStatus(token, statusData: try JSONEncoder().encode(scan3))
            let midRefreshBurst =
                "event: findings.changed\ndata: {}\n\n" +
                "event: history.changed\ndata: {}\n\n" +
                "event: duplicates.done\ndata: {}\n\n"
            async let sentinelDone: Void = EventStormTransport.shared.waitForSentinel(token)
            await EventStormTransport.shared.emitSSE(token, payload: midRefreshBurst)
            await EventStormTransport.shared.releaseHold(token)
            await sentinelDone
            await store.reviewRefreshTask?.value

            let recorded = await EventStormTransport.shared.requests(token)
            let counts = Dictionary(grouping: recorded, by: { $0 }).mapValues(\.count)

            #expect(store.status?.last?.id == "scan-3")
            #expect(counts["/api/v1/status"] == 2)
            #expect(counts["/api/v1/findings"] == 2)
            #expect(counts["/api/v1/reviews"] == 2)
            #expect(recorded.count == 18)
        }
    }
}
