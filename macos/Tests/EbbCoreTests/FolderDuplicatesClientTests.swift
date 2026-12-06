import Foundation
import XCTest
@testable import EbbCore

final class FolderDuplicatesClientTests: XCTestCase {
    override func tearDown() { URLProtocolStub.reset(); super.tearDown() }

    func testFolderEndpointsKeepTheOwnerAndUseBoundedTimeouts() async throws {
        let id = String(repeating: "a", count: 32)
        let folder = "/Users/sample/Archive + 東京"
        let reference = folder + "/Original #1.pdf"
        let request = FolderDuplicatesRequest(id: id, path: folder, referencePath: reference)
        URLProtocolStub.handler = { wire in
            XCTAssertEqual(wire.value(forHTTPHeaderField: "Authorization"), "Bearer folder-fixture")
            let isStart = wire.httpMethod == "POST"
            XCTAssertEqual(wire.url?.path, isStart ? "/api/v1/duplicates/folders" : "/api/v1/duplicates/folders/" + id)
            XCTAssertNil(wire.url?.query, "A private folder path must not enter the URL")
            XCTAssertEqual(wire.timeoutInterval, wire.httpMethod == "DELETE" ? 150 : 30)
            let state = FolderDuplicatesState(id: id, path: folder, state: wire.httpMethod == "DELETE" ? "cancelled" : "running")
            return (HTTPURLResponse(url: wire.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, try JSONEncoder().encode(state))
        }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [URLProtocolStub.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let client = try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47340/api/v1")), token: "folder-fixture", session: session)
        let started = try await client.startFolderDuplicates(request)
        XCTAssertEqual(started.path, folder)
        let progress = try await client.folderDuplicates(id: id)
        XCTAssertEqual(progress.id, id)
        let stopped = try await client.cancelFolderDuplicates(id: id)
        XCTAssertEqual(stopped.state, "cancelled")
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(request)) as? [String: Any])
        XCTAssertEqual(object["referencePath"] as? String, reference)
        XCTAssertEqual(object["path"] as? String, folder)
        XCTAssertNil(object["minSize"])
    }

    func testInvalidOwnerIDsCannotReachTransport() async throws {
        URLProtocolStub.handler = { _ in XCTFail("Invalid owner reached HTTP transport"); throw URLError(.badURL) }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [URLProtocolStub.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let client = try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47340/api/v1")), token: "folder-fixture", session: session)
        for id in ["", "../current", String(repeating: "A", count: 32), String(repeating: "a", count: 31), String(repeating: "a", count: 33), String(repeating: "é", count: 16), String(repeating: "a", count: 32) + "?wait=1"] {
            do { _ = try await client.startFolderDuplicates(.init(id: id, path: "/selected")); XCTFail("Invalid start ID accepted") }
            catch { XCTAssertEqual(error as? EbbClientError, .invalidEndpoint) }
            do { _ = try await client.folderDuplicates(id: id); XCTFail("Invalid read ID accepted") }
            catch { XCTAssertEqual(error as? EbbClientError, .invalidEndpoint) }
            do { _ = try await client.cancelFolderDuplicates(id: id); XCTFail("Invalid cancellation ID accepted") }
            catch { XCTAssertEqual(error as? EbbClientError, .invalidEndpoint) }
        }
    }

    func testPrivateRemovalCarriesOwnerAndKeptCopyWithoutGenericTargets() throws {
        let request = PlanRequest(folderSearch: String(repeating: "b", count: 32), source: "ui",
            duplicates: .init(resultTime: "shown-result", keepPaths: ["/selected/original.pdf"]))
        let data = try JSONEncoder().encode(request)
        let wire = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(wire["folderSearch"] as? String, request.folderSearch)
        for key in ["paths", "findingIds", "preset", "app", "appPaths", "appInspection"] { XCTAssertNil(wire[key]) }
        XCTAssertEqual(try JSONDecoder().decode(PlanRequest.self, from: data), request)
        let legacy = try JSONDecoder().decode(PlanRequest.self, from: Data(#"{"source":"ui","paths":["/scan/a"]}"#.utf8))
        XCTAssertNil(legacy.folderSearch)
        XCTAssertEqual(legacy.paths, ["/scan/a"])
    }

    func testDiscoveryProgressSurvivesBeforeAnyContentComparisonExists() throws {
        let data = Data(#"{"id":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","path":"/selected","state":"running","created":"2026-11-16T10:00:00Z","expires":"2026-11-16T10:15:00Z","discovery":{"dirs":3,"files":20,"bytes":2048,"problems":1,"path":"/selected/archive","elapsedMs":25}}"#.utf8)
        let state = try JSONDecoder().decode(FolderDuplicatesState.self, from: data)
        XCTAssertEqual(state.discovery?.files, 20)
        XCTAssertEqual(state.discovery?.problems, 1)
        XCTAssertNil(state.content); XCTAssertNil(state.result)
        XCTAssertEqual(try JSONDecoder().decode(FolderDuplicatesState.self, from: JSONEncoder().encode(state)), state)
    }
}
