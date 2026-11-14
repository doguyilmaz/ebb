import Foundation

final class ReviewURLProtocol: URLProtocol, @unchecked Sendable {
    private var responseTask: Task<Void, Never>?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let snapshot = request
        responseTask = Task { @Sendable [self, snapshot] in
            do {
                let (status, data) = try await ReviewFixtureTransport.shared.respond(snapshot)
                guard !Task.isCancelled else { return }
                let response = HTTPURLResponse(url: snapshot.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: data)
                client?.urlProtocolDidFinishLoading(self)
            } catch { if !Task.isCancelled { client?.urlProtocol(self, didFailWithError: error) } }
        }
    }
    override func stopLoading() { responseTask?.cancel() }
}
