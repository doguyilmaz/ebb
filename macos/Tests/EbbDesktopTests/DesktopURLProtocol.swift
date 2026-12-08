import Foundation

final class DesktopURLProtocol: URLProtocol, @unchecked Sendable {
    private var responseTask: Task<Void, Never>?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let snapshot = request
        responseTask = Task { @Sendable [self, snapshot] in
            do {
                let data = try await DesktopTransport.shared.respond(snapshot)
                let statusCode = await DesktopTransport.shared.statusCode(for: snapshot)
                guard !Task.isCancelled else { return }
                let response = HTTPURLResponse(url: snapshot.url!, statusCode: statusCode, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: data)
                client?.urlProtocolDidFinishLoading(self)
            } catch { if !Task.isCancelled { client?.urlProtocol(self, didFailWithError: error) } }
        }
    }
    override func stopLoading() { responseTask?.cancel() }
}
