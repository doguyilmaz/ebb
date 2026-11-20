import Foundation

actor EbbEventQueue {
    private let countLimit: Int
    private let byteLimit: Int
    private var events: [EbbEvent] = []
    private var bytes = 0
    private var reader: CheckedContinuation<EbbEvent?, Error>?
    private var sender: (EbbEvent, CheckedContinuation<Void, Error>)?
    private var finished = false
    private var failure: Error?

    init(countLimit: Int = 64, byteLimit: Int = 2 * 1_048_576) {
        precondition(countLimit > 0 && byteLimit > 0)
        self.countLimit = countLimit; self.byteLimit = byteLimit
    }

    func send(_ event: EbbEvent) async throws {
        try await send([event])
    }

    func send(_ batch: [EbbEvent]) async throws {
        try Task.checkCancellation()
        guard !finished else { throw CancellationError() }
        guard !batch.isEmpty else { return }
        defer { if !finished { deliverIfWaiting() } }
        for event in batch {
            try Task.checkCancellation()
            guard !finished else { throw CancellationError() }
            guard size(event) <= byteLimit else { throw EbbClientError.decoding("SSE event exceeds the pending-event byte limit") }
            if coalesceIntoPending(event) { continue }
            if !fits(event) { deliverIfWaiting() }
            if fits(event) { append(event); continue }
            guard sender == nil else { throw EbbClientError.decoding("SSE stream already has a pending producer") }
            try await withCheckedThrowingContinuation { sender = (event, $0) }
        }
    }

    func takeLeadingRefresh(merging event: EbbEvent) -> EbbEvent {
        guard var bestRank = Self.refreshRank(event) else { return event }
        var best = event
        while let first = events.first, let rank = Self.refreshRank(first) {
            bytes -= size(events.removeFirst())
            if rank >= bestRank { best = first; bestRank = rank }
            admitWaitingSender()
        }
        return best
    }

    func next() async throws -> EbbEvent? {
        try Task.checkCancellation()
        if !events.isEmpty {
            let event = events.removeFirst(); bytes -= size(event)
            admitWaitingSender()
            return event
        }
        if finished {
            if let failure { throw failure }
            return nil
        }
        guard reader == nil else { throw EbbClientError.decoding("SSE stream already has a waiting consumer") }
        return try await withCheckedThrowingContinuation { reader = $0 }
    }

    func finish(throwing error: Error? = nil) {
        guard !finished else { return }
        finished = true; failure = error
        if let reader {
            self.reader = nil
            if let error { reader.resume(throwing: error) } else { reader.resume(returning: nil) }
        }
        if let (_, continuation) = sender { sender = nil; continuation.resume(throwing: error ?? CancellationError()) }
    }

    func cancel() {
        events.removeAll(); bytes = 0
        finish(throwing: CancellationError())
    }

    func snapshot() -> (count: Int, bytes: Int, senderWaiting: Bool, readerWaiting: Bool) {
        (events.count, bytes, sender != nil, reader != nil)
    }

    static func refreshRank(_ event: EbbEvent) -> Int? {
        switch event.name {
        case "sync.required": 3
        case "scan.done": 2
        case "findings.changed", "plan.done", "history.changed": 1
        default: nil
        }
    }

    private func deliverIfWaiting() {
        guard let reader, !events.isEmpty else { return }
        self.reader = nil
        let event = events.removeFirst(); bytes -= size(event)
        admitWaitingSender()
        reader.resume(returning: event)
    }

    private func admitWaitingSender() {
        if let (pending, continuation) = sender {
            if coalesceIntoPending(pending) {
                sender = nil; continuation.resume()
            } else if fits(pending) {
                sender = nil; append(pending); continuation.resume()
            }
        }
    }

    private func coalesceIntoPending(_ event: EbbEvent) -> Bool {
        if isProgress(event) {
            for index in events.indices.reversed() {
                guard isProgress(events[index]) else { break }
                if events[index].name == event.name {
                    bytes -= size(events.remove(at: index)); break
                }
            }
            return false
        }
        if let rank = Self.refreshRank(event), let last = events.last, let lastRank = Self.refreshRank(last) {
            if rank < lastRank { return true }
            if bytes - size(last) + size(event) <= byteLimit {
                bytes -= size(events.removeLast())
                append(event)
                return true
            }
        }
        return false
    }

    private func isProgress(_ event: EbbEvent) -> Bool {
        switch event.name {
        case "scan.progress", "duplicates.progress", "plan.progress": true
        default: false
        }
    }
    private func size(_ event: EbbEvent) -> Int { event.name.utf8.count + event.data.count }
    private func fits(_ event: EbbEvent) -> Bool { events.count < countLimit && bytes + size(event) <= byteLimit }
    private func append(_ event: EbbEvent) { events.append(event); bytes += size(event) }
}
