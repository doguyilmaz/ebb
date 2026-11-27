import Foundation
import XCTest
@testable import EbbCore

final class ApplicationPresenceTests: XCTestCase {
    override func tearDown() { URLProtocolStub.reset(); super.tearDown() }

    func testInspectionTargetEncodesOnlyItsOwnedSelectionAndRejectsMixedJSON() throws {
        let selection = ApplicationPresenceSelection(session: String(repeating: "a", count: 32), candidate: String(repeating: "b", count: 32))
        let request = ApplicationInspectionRequest(presence: selection)
        XCTAssertNil(request.path); XCTAssertTrue(request.paths.isEmpty)
        let data = try JSONEncoder().encode(request)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertNil(object["path"]); XCTAssertNil(object["paths"]); XCTAssertNil(object["application"])
        XCTAssertEqual((object["presence"] as? [String: String])?["session"], selection.session)
        XCTAssertEqual(try JSONDecoder().decode(ApplicationInspectionRequest.self, from: data), request)
        for extra in ["path": "/Applications/Other.app", "paths": ["/Applications/Other.app"], "expectedMetadataRevision": "catalogue-observation"] as [String: Any] {
            var mixed = object; mixed[extra.key] = extra.value
            XCTAssertThrowsError(try JSONDecoder().decode(ApplicationInspectionRequest.self, from: JSONSerialization.data(withJSONObject: mixed)))
        }
        let installed = ApplicationInspectionRequest(path: "/Applications/Other.app", paths: ["/Chosen/Other.app"], expectedMetadataRevision: "catalogue-observation")
        XCTAssertEqual(try JSONDecoder().decode(ApplicationInspectionRequest.self, from: JSONEncoder().encode(installed)), installed)
        XCTAssertNil(installed.presence)
    }

    func testSessionAllowsAbsentOptionalArraysWithoutInventingCandidateMeasurements() throws {
        let minimal = #"{"id":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","state":"watching","created":"2026-11-15T00:00:00Z","expires":"2026-11-15T00:30:00Z","locations":null,"candidates":null}"#
        let session = try JSONDecoder().decode(ApplicationPresenceSession.self, from: Data(minimal.utf8))
        XCTAssertTrue(session.candidates.isEmpty); XCTAssertTrue(session.locations.isEmpty); XCTAssertTrue(session.issues.isEmpty)
        XCTAssertNil(session.checked); XCTAssertNil(session.error)
        let app = ApplicationMetadata(name: "Historical Studio", bundleId: "org.example.Studio", path: "/Applications/Studio.app")
        let candidate = ApplicationPresenceCandidate(id: String(repeating: "b", count: 32), application: app, detected: "", checked: "", expires: "", state: "missing", reason: "Not found in the checked locations.")
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(candidate)) as? [String: Any])
        XCTAssertNil(object["bytes"]); XCTAssertNil(object["alloc"]); XCTAssertNil(object["locations"])
        XCTAssertEqual(try JSONDecoder().decode(ApplicationPresenceCandidate.self, from: JSONEncoder().encode(candidate)), candidate)
    }

    func testMissingApplicationReportIsExplicitAndDefaultsOffForOlderHelpers() throws {
        let app = ApplicationMetadata(name: "Studio", bundleId: "org.example.Studio", path: "/Applications/Studio.app")
        let report = ApplicationInspectionReport(application: app, locations: [], complete: true, applicationMissing: true)
        XCTAssertTrue(try JSONDecoder().decode(ApplicationInspectionReport.self, from: JSONEncoder().encode(report)).applicationMissing)
        var legacy = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(report)) as? [String: Any])
        legacy.removeValue(forKey: "applicationMissing")
        XCTAssertFalse(try JSONDecoder().decode(ApplicationInspectionReport.self, from: JSONSerialization.data(withJSONObject: legacy)).applicationMissing)
    }

    func testPresenceClientUsesExactLocalRoutesAndMutuallyExclusiveInspectionBody() async throws {
        let id = String(repeating: "a", count: 32), candidate = String(repeating: "b", count: 32)
        let sessionBody = try JSONEncoder().encode(ApplicationPresenceSession(id: id, state: "watching", created: "", expires: ""))
        URLProtocolStub.handler = { request in
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer test-token")
            let path = request.url!.path
            let status: Int
            let body: Data
            if path == "/api/v1/apps/inspections" {
                XCTAssertEqual(request.httpMethod, "POST")
                XCTAssertEqual(request.timeoutInterval, 30)
                let data = try XCTUnwrap(request.httpBody ?? request.httpBodyStream.map { stream in
                    stream.open(); defer { stream.close() }
                    var bytes = [UInt8](repeating: 0, count: 4096)
                    let count = stream.read(&bytes, maxLength: bytes.count)
                    return Data(bytes.prefix(max(0, count)))
                })
                let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
                XCTAssertNil(object["path"]); XCTAssertNil(object["paths"])
                XCTAssertEqual((object["presence"] as? [String: String])?["candidate"], candidate)
                status = 202
                body = Data("{\"id\":\"\(id)\",\"path\":\"/Applications/Studio.app\",\"state\":\"running\",\"created\":\"\",\"expires\":\"\"}".utf8)
            } else if path == "/api/v1/apps/presence/" + id && request.httpMethod == "DELETE" {
                XCTAssertEqual(request.timeoutInterval, 30)
                status = 204; body = Data()
            } else {
                let methods = ["/api/v1/apps/presence": "POST", "/api/v1/apps/presence/" + id: "GET",
                               "/api/v1/apps/presence/" + id + "/refresh": "POST", "/api/v1/apps/presence/" + id + "/keepalive": "POST",
                               "/api/v1/apps/presence/" + id + "/candidates/" + candidate: "DELETE"]
                XCTAssertEqual(request.httpMethod, try XCTUnwrap(methods[path]))
                XCTAssertEqual(request.timeoutInterval, path == "/api/v1/apps/presence" || path.hasSuffix("/refresh") ? 150 : 30)
                status = 200; body = sessionBody
            }
            return (HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, body)
        }
        let configuration = URLSessionConfiguration.ephemeral; configuration.protocolClasses = [URLProtocolStub.self]
        let transport = URLSession(configuration: configuration); defer { transport.invalidateAndCancel() }
        let client = try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47438/api/v1")), token: "test-token", session: transport)
        _ = try await client.startApplicationPresence(ApplicationPresenceRequest(id: id))
        _ = try await client.applicationPresence(id: id)
        _ = try await client.refreshApplicationPresence(id: id)
        _ = try await client.keepApplicationPresenceAlive(id: id)
        _ = try await client.dismissApplicationPresence(id: id, candidate: candidate)
        _ = try await client.startApplicationInspection(ApplicationInspectionRequest(id: id, presence: ApplicationPresenceSelection(session: id, candidate: candidate)))
        try await client.stopApplicationPresence(id: id)
    }

    func testForgedObservationIdentifiersAreRejectedBeforeTransport() async throws {
        URLProtocolStub.handler = { _ in XCTFail("Invalid observation handle reached transport"); throw EbbClientError.invalidResponse }
        let configuration = URLSessionConfiguration.ephemeral; configuration.protocolClasses = [URLProtocolStub.self]
        let transport = URLSession(configuration: configuration); defer { transport.invalidateAndCancel() }
        let client = try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47438/api/v1")), token: "test-token", session: transport)
        let valid = String(repeating: "a", count: 32)
        for invalid in ["../plans/other", String(repeating: "A", count: 32), "a"] {
            do { _ = try await client.startApplicationPresence(ApplicationPresenceRequest(id: invalid)); XCTFail("Invalid start accepted") } catch { XCTAssertEqual(error as? EbbClientError, .invalidEndpoint) }
            do { _ = try await client.applicationPresence(id: invalid); XCTFail("Invalid read accepted") } catch { XCTAssertEqual(error as? EbbClientError, .invalidEndpoint) }
            do { _ = try await client.refreshApplicationPresence(id: invalid); XCTFail("Invalid refresh accepted") } catch { XCTAssertEqual(error as? EbbClientError, .invalidEndpoint) }
            do { _ = try await client.keepApplicationPresenceAlive(id: invalid); XCTFail("Invalid keepalive accepted") } catch { XCTAssertEqual(error as? EbbClientError, .invalidEndpoint) }
            do { _ = try await client.dismissApplicationPresence(id: valid, candidate: invalid); XCTFail("Invalid dismissal accepted") } catch { XCTAssertEqual(error as? EbbClientError, .invalidEndpoint) }
            do { try await client.stopApplicationPresence(id: invalid); XCTFail("Invalid stop accepted") } catch { XCTAssertEqual(error as? EbbClientError, .invalidEndpoint) }
            do { _ = try await client.startApplicationInspection(ApplicationInspectionRequest(presence: ApplicationPresenceSelection(session: valid, candidate: invalid))); XCTFail("Invalid inspection accepted") } catch { XCTAssertEqual(error as? EbbClientError, .invalidEndpoint) }
        }
    }
}
