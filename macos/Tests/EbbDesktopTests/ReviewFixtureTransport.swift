import EbbCore
import Foundation

actor ReviewFixtureTransport {
    static let shared = ReviewFixtureTransport()
    private struct Fixture {
        var reviews: [PendingReview]
        var writes: [String] = []
        var reads: [String] = []
        var execution: PlanResult?
        var issue: String?
    }
    private var fixtures: [String: Fixture] = [:]

    func register(_ token: String, reviews: [PendingReview], execution: PlanResult? = nil, issue: String? = nil) {
        fixtures[token] = Fixture(reviews: reviews, execution: execution, issue: issue)
    }
    func unregister(_ token: String) { fixtures[token] = nil }
    func writes(_ token: String) -> [String] { fixtures[token]?.writes ?? [] }
    func reads(_ token: String) -> [String] { fixtures[token]?.reads ?? [] }

    func respond(_ request: URLRequest) throws -> (Int, Data) {
        let token = String((request.value(forHTTPHeaderField: "Authorization") ?? "").dropFirst(7))
        guard var fixture = fixtures[token], let url = request.url else { throw URLError(.badURL) }
        let endpoint = url.lastPathComponent
        if request.httpMethod == "GET" { fixture.reads.append(endpoint); fixtures[token] = fixture }
        if request.httpMethod == "POST" {
            fixture.writes.append(endpoint)
            if endpoint == "discard" { fixture.reviews.removeAll { $0.id == url.deletingLastPathComponent().lastPathComponent } }
            fixtures[token] = fixture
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
        if let review = fixture.reviews.first(where: { $0.id == endpoint }) { return (200, try JSONEncoder().encode(review)) }
        if endpoint == "status" {
            let status = Status(version: "0.8.8", scan: ScanState(running: false), defaultRoot: "/scan", fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: true)
            return (200, try JSONEncoder().encode(status))
        }
        return (404, Data(#"{"error":"No fixture review","code":"no-plan"}"#.utf8))
    }
}
