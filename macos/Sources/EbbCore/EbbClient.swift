import Foundation

public actor EbbClient {
    static let engineSession: URLSession = {
        // Authenticated engine reads contain current filesystem state.
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }()

    private let baseURL: URL
    private let token: String
    private let session: URLSession?
    private let desktop: DesktopEndpoint?

    public init(desktopInstance: String, pid: Int, token: String) throws {
        guard Self.isValidToken(token) else { throw EbbClientError.invalidToken }
        self.desktop = try DesktopEndpoint(instance: desktopInstance, pid: pid)
        self.baseURL = URL(string: "ebb://local/api/v1")!
        self.token = token
        self.session = nil
    }

    public init(baseURL: URL, token: String) throws {
        try self.init(baseURL: baseURL, token: token, session: Self.engineSession)
    }

    public init(baseURL: URL, token: String, session: URLSession) throws {
        guard Self.isValidBaseURL(baseURL) else {
            throw EbbClientError.invalidEndpoint
        }
        guard Self.isValidToken(token) else {
            throw EbbClientError.invalidToken
        }
        self.baseURL = Self.normalizedBaseURL(baseURL)
        self.token = token
        self.session = session
        self.desktop = nil
    }

    public func get<Response: Decodable & Sendable>(
        _ path: String,
        as type: Response.Type = Response.self,
        timeout: TimeInterval? = nil
    ) async throws -> Response {
        try await perform(path: path, method: "GET", body: nil, as: type, timeout: timeout)
    }

    public func post<Response: Decodable & Sendable>(
        _ path: String,
        as type: Response.Type = Response.self,
        timeout: TimeInterval? = nil
    ) async throws -> Response {
        try await perform(path: path, method: "POST", body: nil, as: type, timeout: timeout)
    }

    public func post<Body: Encodable & Sendable, Response: Decodable & Sendable>(
        _ path: String,
        body: Body,
        as type: Response.Type = Response.self,
        timeout: TimeInterval? = nil
    ) async throws -> Response {
        let encoded: Data
        do {
            encoded = try JSONEncoder().encode(body)
        } catch {
            throw EbbClientError.decoding("request could not be encoded: " + error.localizedDescription)
        }
        return try await perform(path: path, method: "POST", body: encoded, as: type, timeout: timeout)
    }

    public func delete<Response: Decodable & Sendable>(
        _ path: String,
        as type: Response.Type = Response.self,
        timeout: TimeInterval? = nil
    ) async throws -> Response {
        try await perform(path: path, method: "DELETE", body: nil, as: type, timeout: timeout)
    }

    /// Opens one authenticated, bounded live event subscription. The iterator
    /// owns request cancellation; progress may coalesce between control events.
    public func events() async throws -> EbbEventStream {
        try Task.checkCancellation()
        if let desktop, let url = makeURL(path: "/events?resync=1") {
            let request = try desktop.request(token: token, method: "GET", url: url, body: nil)
            return EbbEventStream { queue in
                let socket = try DesktopSocket(endpoint: desktop, timeout: 60)
                var first: Data? = request
                while true {
                    let (bytes, header) = try await socket.frame(first)
                    first = nil
                    guard header.statusCode == 200, header.kind == 0 else { throw EbbClientError.invalidResponse }
                    if bytes.isEmpty { continue }
                    guard let split = bytes.firstIndex(of: 10), split > 0,
                          let name = String(data: bytes[..<split], encoding: .utf8) else { throw EbbClientError.invalidResponse }
                    try await queue.send(EbbEvent(name: name, data: Data(bytes[(split + 1)...])))
                }
            }
        }
        guard let session else { throw EbbClientError.invalidEndpoint }
        var request = try makeRequest(path: "/events?resync=1", method: "GET", body: nil, timeout: 60)
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        let streamRequest = request
        return EbbEventStream { queue in try await SSEEventReader.read(streamRequest, session: session, into: queue) }
    }

    private func perform<Response: Decodable & Sendable>(
        path: String,
        method: String,
        body: Data?,
        as type: Response.Type,
        timeout: TimeInterval? = nil
    ) async throws -> Response {
        let (data, http) = try await send(path: path, method: method, body: body, timeout: timeout)
        guard (200..<300).contains(http.statusCode) else {
            throw Self.httpError(status: http.statusCode, data: data)
        }
        if http.kind != 0 {
            return try DesktopListDecoder.decode(data, kind: http.kind, as: type)
        }
        if data.isEmpty {
            if let empty = EmptyResponse() as? Response { return empty }
            throw EbbClientError.invalidResponse
        }
        do { return try JSONDecoder().decode(type, from: data) }
        catch { throw EbbClientError.decoding(error.localizedDescription) }
    }

    func send(path: String, method: String, body: Data?, timeout: TimeInterval? = nil) async throws -> (Data, EngineResponse) {
        try Task.checkCancellation()
        let duration = timeout ?? (method == "GET" ? 30 : 660)
        if let desktop, let url = makeURL(path: path) {
            let request = try desktop.request(token: token, method: method, url: url, body: body)
            return try await DesktopSocket(endpoint: desktop, timeout: duration).frame(request)
        }
        guard let session else { throw EbbClientError.invalidEndpoint }
        let request = try makeRequest(path: path, method: method, body: body, timeout: duration)
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError {
            throw EbbClientError.transport(error)
        }
        guard let http = response as? HTTPURLResponse else {
            throw EbbClientError.invalidResponse
        }
        return (data, EngineResponse(statusCode: http.statusCode))
    }

    private func makeRequest(
        path: String,
        method: String,
        body: Data?,
        timeout: TimeInterval
    ) throws -> URLRequest {
        guard let url = makeURL(path: path) else {
            throw EbbClientError.invalidEndpoint
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = timeout
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return request
    }

    private func makeURL(path: String) -> URL? {
        guard !path.contains("://"), !path.hasPrefix("//"), !path.contains("#") else {
            return nil
        }
        guard let relative = URLComponents(string: path), relative.scheme == nil,
              relative.host == nil, relative.user == nil, relative.password == nil,
              relative.fragment == nil else {
            return nil
        }

        let decodedPath = relative.percentEncodedPath.removingPercentEncoding ?? relative.path
        let segments = decodedPath.split(separator: "/", omittingEmptySubsequences: true)
        guard !segments.contains(where: { $0 == "." || $0 == ".." }) else {
            return nil
        }

        var base = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)
        guard base != nil else { return nil }
        let basePath = base!.percentEncodedPath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let relativePath = relative.percentEncodedPath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let combined = [basePath, relativePath].filter { !$0.isEmpty }.joined(separator: "/")
        base!.percentEncodedPath = "/" + combined

        // Preserve form encoding. Rebuilding queryItems turns %2B into '+' and
        // Go then reads a different filename because it treats '+' as a space.
        base!.percentEncodedQuery = relative.percentEncodedQuery
        base!.fragment = nil
        return base!.url
    }

    private static func isValidBaseURL(_ url: URL) -> Bool {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme?.lowercased() == "http",
              let host = components.host?.lowercased(),
              ["127.0.0.1", "localhost", "::1"].contains(host),
              components.user == nil,
              components.password == nil,
              components.query == nil,
              components.fragment == nil else {
            return false
        }
        let path = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return path == "api/v1"
    }

    private static func normalizedBaseURL(_ url: URL) -> URL {
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        components.path = "/api/v1"
        components.query = nil
        components.fragment = nil
        return components.url!
    }

    private static func isValidToken(_ token: String) -> Bool {
        !token.isEmpty && token.rangeOfCharacter(from: .whitespacesAndNewlines) == nil &&
            !token.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) })
    }

    static func httpError(status: Int, data: Data?) -> EbbClientError {
        if let data, let payload = try? JSONDecoder().decode(APIErrorPayload.self, from: data), !payload.error.isEmpty {
            return .http(status: status, message: payload.error, code: payload.code)
        }
        return .http(status: status, message: HTTPURLResponse.localizedString(forStatusCode: status), code: nil)
    }
}
