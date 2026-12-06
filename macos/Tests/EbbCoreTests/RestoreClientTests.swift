import Foundation
import XCTest
@testable import EbbCore

final class RestoreClientTests: XCTestCase {
    override func tearDown() { URLProtocolStub.reset(); super.tearDown() }
    private let original = EbbCore.Operation(id: "file", planId: "plan", path: "/SampleDisk/File", action: "trash", time: "2026-11-14T12:00:00Z", bytes: 42, result: "done")

    func testLegacyEmptySuccessStillCompletes() async throws {
        let (client, session) = try makeClient(status: 204, result: nil); defer { session.invalidateAndCancel() }
        let outcome = try await client.restoreOperation(original)
        XCTAssertEqual(outcome, .completed)
    }
    func testMatchingReceiptFailurePreservesTheCompletedRestore() async throws {
        let result = RestoreResult(operation: restored(logError: "fixture receipt failure"), receiptSaved: false)
        let (client, session) = try makeClient(status: 500, result: result); defer { session.invalidateAndCancel() }
        let outcome = try await client.restoreOperation(original)
        XCTAssertEqual(outcome, RestoreOutcome.needsAttention(result))
        do { let _: EmptyResponse = try await client.post("/ops/file/undo"); XCTFail("generic POST accepted a partial error") }
        catch EbbClientError.http(let status, _, let code) { XCTAssertEqual(status, 500); XCTAssertEqual(code, "restore-incomplete") }
    }
    func testSavedReceiptWithScanFailurePreservesItsFollowup() async throws {
        let result = RestoreResult(operation: restored(), receiptSaved: true, scanError: "fixture scan save failure")
        let (client, session) = try makeClient(status: 500, result: result); defer { session.invalidateAndCancel() }
        let outcome = try await client.restoreOperation(original)
        XCTAssertEqual(outcome, RestoreOutcome.needsAttention(result))
    }
    func testMismatchedOrContradictoryReceiptsCannotClaimARestore() async throws {
        let cases: [RestoreResult] = [
            .init(operation: restored(id: "undo-other", logError: "fixture"), receiptSaved: false),
            .init(operation: restored(path: "/Other", logError: "fixture"), receiptSaved: false),
            .init(operation: restored(plan: "other", logError: "fixture"), receiptSaved: false),
            .init(operation: restored(bytes: 43, logError: "fixture"), receiptSaved: false),
            .init(operation: restored(action: "trash", logError: "fixture"), receiptSaved: false),
            .init(operation: restored(result: "failed", logError: "fixture"), receiptSaved: false),
            .init(operation: restored(logError: "fixture"), receiptSaved: true),
            .init(operation: restored(), receiptSaved: false),
            .init(operation: restored(), receiptSaved: true)
        ]
        for result in cases {
            let (client, session) = try makeClient(status: 500, result: result); defer { session.invalidateAndCancel() }
            do { _ = try await client.restoreOperation(original); XCTFail("unrelated/contradictory restore accepted") }
            catch EbbClientError.http(let status, _, _) { XCTAssertEqual(status, 500) }
        }
    }
    func testRefusalStatusCannotCarryARestoredOutcome() async throws {
        for status in [400, 409, 503] {
            let (client, session) = try makeClient(status: status, result: .init(operation: restored(logError: "fixture"), receiptSaved: false)); defer { session.invalidateAndCancel() }
            do { _ = try await client.restoreOperation(original); XCTFail("pre-restore refusal accepted") }
            catch EbbClientError.http(let actual, _, _) { XCTAssertEqual(actual, status) }
        }
    }

    private func restored(id: String = "undo-file", path: String = "/SampleDisk/File", plan: String = "plan", bytes: UInt64 = 42, action: String = "undo", result: String = "done", logError: String? = nil) -> EbbCore.Operation {
        .init(id: id, planId: plan, path: path, action: action, time: "2026-11-14T12:01:00Z", bytes: bytes, result: result, logError: logError)
    }
    private func makeClient(status: Int, result: RestoreResult?) throws -> (EbbClient, URLSession) {
        var body = Data()
        if let result {
            body = try JSONSerialization.data(withJSONObject: ["error": "restored file; followup needs attention", "code": "restore-incomplete", "result": JSONSerialization.jsonObject(with: JSONEncoder().encode(result))])
        }
        let responseData = body
        URLProtocolStub.handler = { request in
            let url = try XCTUnwrap(request.url)
            return (try XCTUnwrap(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])), responseData)
        }
        let configuration = URLSessionConfiguration.ephemeral; configuration.protocolClasses = [URLProtocolStub.self]
        let session = URLSession(configuration: configuration)
        let value = try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: "restore-fixture", session: session)
        return (value, session)
    }
}
