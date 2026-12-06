import Foundation

/// A finite header/hello followed by a held HTTP body, in an ephemeral test session.
final class EventStreamURLProtocol: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var started: (@Sendable () -> Void)?
    nonisolated(unsafe) private static var stopped: (@Sendable () -> Void)?

    static func configure(started: (@Sendable () -> Void)?, stopped: (@Sendable () -> Void)?) {
        lock.lock(); self.started = started; self.stopped = stopped; lock.unlock()
    }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "text/event-stream"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data("event: hello\ndata: {}\n\n".utf8))
        Self.lock.lock(); let callback = Self.started; Self.lock.unlock(); callback?()
    }
    override func stopLoading() {
        Self.lock.lock(); let callback = Self.stopped; Self.lock.unlock(); callback?()
    }
}
