import EbbCore
import XCTest
@testable import EbbDesktop

@MainActor
final class BrowseDetailReviewTests: XCTestCase {
    private let file = "/Studio Review/Archive/Review Copy.mov"
    private let other = "/Studio Review/Archive/Other.zip"

    func testTheDetailHandsOffTheExactDraftWithoutExecutingIt() async throws {
        try await fixture { store, token in
            let draft = try XCTUnwrap(BrowseDetailReview(store: store, path: file))
            XCTAssertNil(store.reviewPlan)
            let before = await ReviewFixtureTransport.shared.requests(token)
            XCTAssertTrue(before.isEmpty)

            await draft.open(in: store)

            let requests = await ReviewFixtureTransport.shared.requests(token)
            let request = try XCTUnwrap(requests.first)
            XCTAssertEqual(requests.count, 1)
            XCTAssertEqual(request.method, "POST")
            XCTAssertEqual(request.path, "/api/v1/plans")
            XCTAssertEqual(try JSONDecoder().decode(PlanRequest.self, from: request.body),
                           PlanRequest(findingIds: ["cache"], paths: [other, file], source: "ui"))
            XCTAssertEqual(store.reviewPlan?.id, "detail-review")
            XCTAssertEqual(store.selectedPaths, [file, other])
            XCTAssertEqual(store.selectedFindings, ["cache"])
        }
    }

    func testAChangedDraftScanOrConnectionDoesNotOpenTheDetailReview() async throws {
        try await fixture { store, token in
            let draft = try XCTUnwrap(BrowseDetailReview(store: store, path: file))
            store.selectedFindings = ["different-cache"]
            await draft.open(in: store)
            store.selectedFindings = ["cache"]
            store.status = status(scanID: "replacement")
            await draft.open(in: store)
            store.status = status(scanID: "original")
            store.connection = .ready(try client(token: token))
            await draft.open(in: store)

            let requests = await ReviewFixtureTransport.shared.requests(token)
            XCTAssertTrue(requests.isEmpty)
            XCTAssertNil(store.reviewPlan)
            XCTAssertEqual(store.selectedPaths, [file, other])
        }
    }

    private func fixture(_ run: (EbbStore, String) async throws -> Void) async throws {
        let token = "browse-detail-" + UUID().uuidString
        let store = EbbStore()
        store.connection = .ready(try client(token: token))
        store.status = status(scanID: "original")
        store.selectedPaths = [file, other]
        store.selectedFindings = ["cache"]
        let plan = Plan(id: "detail-review", created: "", expires: "2100-01-01T00:00:00Z",
                        source: "ui", needsApproval: true)
        let data = try JSONEncoder().encode(plan)
        await ReviewFixtureTransport.shared.register(token, reviews: [])
        await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/plans", data: data)
        do { try await run(store, token) }
        catch {
            await ReviewFixtureTransport.shared.unregister(token)
            throw error
        }
        await ReviewFixtureTransport.shared.unregister(token)
    }

    private func status(scanID: String) -> Status {
        let root = "/Studio Review"
        return Status(version: "1.0.0", scan: .init(running: false),
                      last: Meta(id: scanID, time: "2026-11-25T00:00:00Z", root: root, scanned: 100, files: 2),
                      defaultRoot: root, fullDiskAccess: true, access: .init(kind: "full"), askAvailable: false, sandboxed: true)
    }

    private func client(token: String) throws -> EbbClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ReviewURLProtocol.self]
        return try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: token,
                             session: URLSession(configuration: configuration))
    }
}
