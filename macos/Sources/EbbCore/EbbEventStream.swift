import Foundation

/// One owned engine subscription, consumed once. Releasing the stream or its
/// iterator, or cancelling the consuming task, cancels the request.
public final class EbbEventStream: AsyncSequence, Sendable {
    public typealias Element = EbbEvent
    public typealias AsyncIterator = EbbEventIterator
    private let queue: EbbEventQueue
    private let producer: Task<Void, Never>

    init(queue: EbbEventQueue = EbbEventQueue(), produce: @escaping @Sendable (EbbEventQueue) async throws -> Void) {
        self.queue = queue
        producer = Task {
            do {
                try Task.checkCancellation()
                try await produce(queue)
                await queue.finish()
            }
            catch is CancellationError { await queue.cancel() }
            catch { await queue.finish(throwing: error) }
        }
    }
    deinit { producer.cancel(); let queue = queue; Task { await queue.cancel() } }

    public func makeAsyncIterator() -> EbbEventIterator { EbbEventIterator(stream: self) }

    /// Cancels both sides of the subscription and waits for the engine reader to exit.
    public func close() async {
        producer.cancel()
        await queue.cancel()
        await producer.value
    }

    public func coalescePendingRefresh(_ event: EbbEvent) async throws -> EbbEvent {
        guard EbbEventQueue.refreshRank(event) != nil else { return event }
        try await Task.sleep(nanoseconds: 50_000_000)
        return await queue.takeLeadingRefresh(merging: event)
    }

    func next() async throws -> EbbEvent? {
        try await withTaskCancellationHandler {
            do {
                try Task.checkCancellation()
                let event = try await queue.next()
                try Task.checkCancellation()
                return event
            } catch { try Task.checkCancellation(); throw error }
        } onCancel: { cancel() }
    }

    func cancel() {
        producer.cancel()
        let queue = queue
        Task { await queue.cancel() }
    }
}
