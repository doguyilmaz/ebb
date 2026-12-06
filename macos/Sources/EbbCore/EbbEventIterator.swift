public final class EbbEventIterator: AsyncIteratorProtocol, Sendable {
    private let stream: EbbEventStream
    init(stream: EbbEventStream) { self.stream = stream }
    deinit { stream.cancel() }
    public func next() async throws -> EbbEvent? { try await stream.next() }
}
