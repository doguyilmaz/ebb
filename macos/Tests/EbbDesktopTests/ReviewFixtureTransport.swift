import EbbCore
import Foundation

actor ReviewFixtureTransport {
    static let shared = ReviewFixtureTransport()
    private struct Fixture {
        var reviews: [PendingReview]
        var writes: [String] = []
        var reads: [String] = []
        var requests: [RecordedFixtureRequest] = []
        var execution: PlanResult?
        var issue: String?
        var readFailure: String?
        var writeFailure: String?
        var findings: [FindingView] = []
        var historyDiff: DiffResponse?
        var restore: RestoreResult?
        var operationPages: [String: OperationPageResponse] = [:]
        var operationPageFailures: [String: Int] = [:]
        var operations: [EbbCore.Operation]?
        var responses: [String: (Int, Data)] = [:]
    }
    private var fixtures: [String: Fixture] = [:]
    private var gates: [String: ReviewResponseGate] = [:]

    func register(_ token: String, reviews: [PendingReview], execution: PlanResult? = nil, issue: String? = nil, findings: [FindingView] = [], historyDiff: DiffResponse? = nil, restore: RestoreResult? = nil) {
        fixtures[token] = Fixture(reviews: reviews, execution: execution, issue: issue)
        fixtures[token]?.findings = findings
        fixtures[token]?.historyDiff = historyDiff
        fixtures[token]?.restore = restore
    }
    func unregister(_ token: String) async {
        fixtures[token] = nil
        await gates.removeValue(forKey: token)?.release()
    }
    func hold(_ token: String, endpoint: String) -> ReviewResponseGate {
        let gate = ReviewResponseGate(endpoint: endpoint)
        gates[token] = gate
        return gate
    }
    func failReads(_ token: String, message: String) { fixtures[token]?.readFailure = message }
    func failWrites(_ token: String, message: String) { fixtures[token]?.writeFailure = message }
    func writes(_ token: String) -> [String] { fixtures[token]?.writes ?? [] }
    func reads(_ token: String) -> [String] { fixtures[token]?.reads ?? [] }
    func requests(_ token: String) -> [RecordedFixtureRequest] { fixtures[token]?.requests ?? [] }
    func setOperationPages(_ token: String, pages: [String: OperationPageResponse], failures: [String: Int] = [:]) {
        fixtures[token]?.operationPages = pages; fixtures[token]?.operationPageFailures = failures
    }
    func setOperations(_ token: String, operations: [EbbCore.Operation]) { fixtures[token]?.operations = operations }
    func respondWith(_ token: String, method: String = "GET", path: String, status: Int = 200, data: Data) {
        fixtures[token]?.responses[method + " /api/v1" + path] = (status, data)
    }

    func respond(_ request: URLRequest) async throws -> (Int, Data) {
        let token = String((request.value(forHTTPHeaderField: "Authorization") ?? "").dropFirst(7))
        if let url = request.url {
            var body = request.httpBody ?? Data()
            if body.isEmpty, let stream = request.httpBodyStream {
                stream.open(); defer { stream.close() }
                var buffer = [UInt8](repeating: 0, count: 4096)
                while true {
                    let count = stream.read(&buffer, maxLength: buffer.count)
                    if count <= 0 { break }
                    body.append(contentsOf: buffer.prefix(count))
                }
            }
            fixtures[token]?.requests.append(.init(method: request.httpMethod ?? "GET", path: url.path, body: body))
        }
        if let gate = gates[token], let endpoint = request.url?.lastPathComponent { await gate.pause(endpoint) }
        guard var fixture = fixtures[token], let url = request.url else { throw URLError(.badURL) }
        let endpoint = url.lastPathComponent
        if request.httpMethod == "GET" { fixture.reads.append(endpoint); fixtures[token] = fixture }
        if let response = fixture.responses[(request.httpMethod ?? "GET") + " " + url.path] {
            if request.httpMethod != "GET" { fixture.writes.append(endpoint); fixtures[token] = fixture }
            return response
        }
        if request.httpMethod == "GET", let error = fixture.readFailure {
            return (503, try JSONSerialization.data(withJSONObject: ["error": error, "code": "fixture-unavailable"]))
        }
        if request.httpMethod == "POST" {
            fixture.writes.append(endpoint)
            if endpoint == "discard" { fixture.reviews.removeAll { $0.id == url.deletingLastPathComponent().lastPathComponent } }
            fixtures[token] = fixture
            if let message = fixture.writeFailure { return (503, try JSONSerialization.data(withJSONObject: ["error": message, "code": "fixture-unavailable"])) }
            if endpoint == "ignores" { return (200, Data("{}".utf8)) }
            if endpoint == "undo" || endpoint == "restore-reviewed" {
                if let result = fixture.restore {
                    return (500, try JSONSerialization.data(withJSONObject: ["error": "restored fixture; followup needs attention", "code": "restore-incomplete", "result": JSONSerialization.jsonObject(with: JSONEncoder().encode(result))]))
                }
                return (204, Data())
            }
            if endpoint == "discard" { return (204, Data()) }
            if endpoint == "approve", let review = fixture.reviews.first(where: { $0.id == url.deletingLastPathComponent().lastPathComponent }) {
                return (200, try JSONEncoder().encode(review.plan))
            }
            if endpoint == "execute", let result = fixture.execution {
                fixture.reviews.removeAll { $0.id == result.planId }
                fixtures[token] = fixture
                let data = try JSONEncoder().encode(result)
                if let issue = fixture.issue {
                    return (500, try JSONSerialization.data(withJSONObject: ["error": issue, "code": "cleanup-incomplete", "result": JSONSerialization.jsonObject(with: data)]))
                }
                return (200, data)
            }
        }
        if endpoint == "reviews" { return (200, try JSONEncoder().encode(ReviewsResponse(reviews: fixture.reviews))) }
        if endpoint == "findings" { return (200, try JSONEncoder().encode(FindingsResponse(findings: fixture.findings))) }
        if endpoint == "page" {
            let cursor = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "cursor" }?.value ?? ""
            fixture.reads.append("page:" + cursor); fixtures[token] = fixture
            if let status = fixture.operationPageFailures[cursor] { return (status, Data(#"{"error":"Fixture history changed or unavailable","code":"history-changed"}"#.utf8)) }
            if let page = fixture.operationPages[cursor] { return (200, try JSONEncoder().encode(page)) }
        }
        if endpoint == "ops" { return (200, try JSONEncoder().encode(OpsResponse(ops: fixture.operations ?? fixture.restore.map { [$0.operation] } ?? []))) }
        if endpoint == "diff", let diff = fixture.historyDiff { return (200, try JSONEncoder().encode(diff)) }
        if let review = fixture.reviews.first(where: { $0.id == endpoint }) { return (200, try JSONEncoder().encode(review)) }
        if endpoint == "status" {
            let status = Status(version: "0.8.8", scan: ScanState(running: false), defaultRoot: "/scan", fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: true)
            return (200, try JSONEncoder().encode(status))
        }
        return (404, Data(#"{"error":"No fixture review","code":"no-plan"}"#.utf8))
    }
}
