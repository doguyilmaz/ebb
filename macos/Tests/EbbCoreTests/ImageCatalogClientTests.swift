import Foundation
import XCTest
@testable import EbbCore

final class ImageCatalogClientTests: XCTestCase {
    override func tearDown() { URLProtocolStub.reset(); super.tearDown() }

    func testPrivateEndpointsPreserveIdentityPagingAndExplicitErrors() async throws {
        let id = String(repeating: "a", count: 32), folder = "/Users/sample/Photos + 東京"
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [URLProtocolStub.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let client = try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47340/api/v1")), token: "image-fixture", session: session)
        let state = ImageCatalogState(id: id, path: folder, state: "running", created: "now", expires: "later")
        URLProtocolStub.handler = { wire in
            XCTAssertEqual(wire.value(forHTTPHeaderField: "Authorization"), "Bearer image-fixture")
            XCTAssertEqual(wire.timeoutInterval, wire.httpMethod == "DELETE" ? 150 : 30)
            XCTAssertFalse(wire.url!.absoluteString.contains("Photos"), "Personal paths belong in request bodies")
            let path = wire.url!.path
            if path.hasSuffix("/entries") {
                XCTAssertEqual(wire.url?.query, "offset=256&limit=128")
                return (HTTPURLResponse(url: wire.url!, statusCode: 410, httpVersion: nil, headerFields: nil)!, Data(#"{"error":"expired","code":"image-catalog-expired"}"#.utf8))
            }
            if path.hasSuffix("/check") {
                XCTAssertEqual(wire.httpMethod, "POST")
                return (HTTPURLResponse(url: wire.url!, statusCode: 409, httpVersion: nil, headerFields: nil)!, Data(#"{"error":"changed","code":"image-catalog-changed"}"#.utf8))
            }
            XCTAssertEqual(path, wire.httpMethod == "POST" ? "/api/v1/duplicates/images" : "/api/v1/duplicates/images/" + id)
            XCTAssertNil(wire.url?.query)
            return (HTTPURLResponse(url: wire.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, try JSONEncoder().encode(state))
        }
        let started = try await client.startImageCatalog(.init(id: id, path: folder))
        XCTAssertEqual(started.path, folder)
        let current = try await client.imageCatalog(id: id)
        XCTAssertEqual(current.id, id)
        do { _ = try await client.imageCatalogPage(id: id, offset: 256, limit: 128); XCTFail("Expired page returned data") }
        catch EbbClientError.http(let status, _, let code) { XCTAssertEqual(status, 410); XCTAssertEqual(code, "image-catalog-expired") }
        do { _ = try await client.checkImageCatalog(id: id, paths: [folder + "/a #1.png"]); XCTFail("Changed check returned data") }
        catch EbbClientError.http(let status, _, let code) { XCTAssertEqual(status, 409); XCTAssertEqual(code, "image-catalog-changed") }
        _ = try await client.cancelImageCatalog(id: id)
        let wire = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(ImageCatalogCheckRequest(paths: [folder + "/a #1.png"]))) as? [String: Any])
        XCTAssertEqual(Set(wire.keys), ["paths"])
        XCTAssertEqual(wire["paths"] as? [String], [folder + "/a #1.png"])
    }

    func testMalformedOwnersAndUnboundedRequestsNeverReachTransport() async throws {
        URLProtocolStub.handler = { _ in XCTFail("Invalid request reached transport"); throw URLError(.badURL) }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [URLProtocolStub.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let client = try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47340/api/v1")), token: "fixture", session: session)
        for id in ["", "../current", String(repeating: "A", count: 32), String(repeating: "a", count: 31), String(repeating: "a", count: 32) + "?wait=1"] {
            do { _ = try await client.startImageCatalog(.init(id: id, path: "/selected")); XCTFail("Invalid start") } catch { XCTAssertEqual(error as? EbbClientError, .invalidEndpoint) }
            do { _ = try await client.imageCatalog(id: id); XCTFail("Invalid state") } catch { XCTAssertEqual(error as? EbbClientError, .invalidEndpoint) }
            do { _ = try await client.imageCatalogPage(id: id, offset: 0); XCTFail("Invalid page") } catch { XCTAssertEqual(error as? EbbClientError, .invalidEndpoint) }
            do { _ = try await client.checkImageCatalog(id: id, paths: ["/a"]); XCTFail("Invalid check") } catch { XCTAssertEqual(error as? EbbClientError, .invalidEndpoint) }
            do { _ = try await client.cancelImageCatalog(id: id); XCTFail("Invalid cancellation") } catch { XCTAssertEqual(error as? EbbClientError, .invalidEndpoint) }
        }
        let id = String(repeating: "b", count: 32)
        for (offset, limit) in [(-1, 1), (0, 0), (0, 257)] {
            do { _ = try await client.imageCatalogPage(id: id, offset: offset, limit: limit); XCTFail("Invalid page bounds") } catch { XCTAssertEqual(error as? EbbClientError, .invalidEndpoint) }
        }
        for paths in [[], ["/a", "/a"], (0..<514).map { "/file-\($0)" }] {
            do { _ = try await client.checkImageCatalog(id: id, paths: paths); XCTFail("Invalid batch") } catch { XCTAssertEqual(error as? EbbClientError, .invalidEndpoint) }
        }
    }
}
