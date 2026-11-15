import Foundation
import XCTest
@testable import EbbCore

final class ApplicationInspectionTests: XCTestCase {
    override func tearDown() { URLProtocolStub.reset(); super.tearDown() }

    func testUnknownMeasurementsRemainUnknownWhileMeasuredZeroIsSelectable() throws {
        let payload = #"{"id":"11111111111111111111111111111111","path":"/Applications/Example.app","state":"ready","created":"","expires":"","report":{"application":{"name":"Example","bundleId":"com.example.app","path":"/Applications/Example.app","apple":false,"rootOwned":false,"requiresAuthorization":false},"locations":[{"path":"/data/empty","relation":"identifier","shared":false,"uncertain":false,"role":"data","state":"measured","bytes":0,"alloc":0},{"path":"/data/shared","relation":"identifier","shared":true,"uncertain":false,"role":"data","state":"kept","keptBecause":"Shared data"},{"path":"/data/incomplete","relation":"identifier","shared":false,"uncertain":false,"role":"data","state":"measured"}],"complete":true}}"#
        let result = try JSONDecoder().decode(ApplicationInspection.self, from: Data(payload.utf8))
        let report = try XCTUnwrap(result.report)
        XCTAssertTrue(result.isTerminal)
        XCTAssertTrue(report.issues.isEmpty)
        XCTAssertEqual(report.locations[0].bytes, 0)
        XCTAssertTrue(report.locations[0].canSelectForRemoval)
        XCTAssertNil(report.locations[1].bytes)
        XCTAssertFalse(report.locations[1].canSelectForRemoval)
        XCTAssertNil(report.locations[2].bytes)
        XCTAssertFalse(report.locations[2].canSelectForRemoval)
    }

    func testInspectionIdentityIsExplicitAndLegacyRequestsOmitIt() throws {
        let request = ApplicationInspectionRequest(path: "/Applications/Example.app")
        XCTAssertEqual(request.id.count, 32)
        XCTAssertTrue(request.id.allSatisfy { "0123456789abcdef".contains($0) })
        let plan = PlanRequest(app: request.path, appPaths: ["/data/selected"], appInspection: request.id, source: "native-app-reset")
        let encoded = try JSONEncoder().encode(plan)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        XCTAssertEqual(object["appInspection"] as? String, request.id)
        XCTAssertNil(object["paths"])
        XCTAssertEqual(try JSONDecoder().decode(PlanRequest.self, from: encoded), plan)
        let legacy = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(PlanRequest(app: request.path))) as? [String: Any])
        XCTAssertNil(legacy["appInspection"])
    }

    func testWaitUsesOwnedIdentityAndEnoughTimeForEngineDeadline() async throws {
        let id = String(repeating: "a", count: 32)
        URLProtocolStub.handler = { request in
            XCTAssertEqual(request.url?.path, "/api/v1/apps/inspections/" + id)
            XCTAssertEqual(request.url?.query, "wait=1")
            XCTAssertEqual(request.timeoutInterval, 150, accuracy: 0.001)
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer test-token")
            return (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data("{\"id\":\"\(id)\",\"path\":\"/Applications/App.app\",\"state\":\"cancelled\",\"created\":\"\",\"expires\":\"\"}".utf8))
        }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [URLProtocolStub.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let client = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47340/api/v1")!, token: "test-token", session: session)
        let result = try await client.waitForApplicationInspection(id: id)
        XCTAssertEqual(result.id, id)
        XCTAssertEqual(result.state, "cancelled")
        do { _ = try await client.waitForApplicationInspection(id: "../plans/other"); XCTFail("invalid identity reached transport") }
        catch { XCTAssertEqual(error as? EbbClientError, .invalidEndpoint) }
    }
}
