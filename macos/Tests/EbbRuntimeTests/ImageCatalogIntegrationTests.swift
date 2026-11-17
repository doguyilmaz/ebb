import EbbCore
import Foundation
import XCTest
@testable import EbbRuntime

final class ImageCatalogIntegrationTests: XCTestCase {
    func testNativeCatalogPagingGuardedVisionAndRetirementAgainstOwnedHelper() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard environment["EBB_IMAGE_CATALOG_PROBE"] == "1" else { throw XCTSkip("Run scripts/native-image-catalog-smoke.py with an owned helper") }
        guard environment["EBB_SANDBOX"] == "1", let home = environment["EBB_HOME"], let rawPort = environment["EBB_PORT"], let port = Int(rawPort), (1...65535).contains(port) else { XCTFail("Owned home and port required"); return }
        let root = URL(fileURLWithPath: home).resolvingSymlinksInPath(), fixture = URL(fileURLWithPath: home).resolvingSymlinksInPath().deletingLastPathComponent()
        let temporaryRoot = URL(fileURLWithPath: "/private/tmp").resolvingSymlinksInPath()
        guard fixture.deletingLastPathComponent().path == temporaryRoot.path, fixture.lastPathComponent.hasPrefix("ebb-native-image-catalog-"), root.lastPathComponent == "home" else { XCTFail("Refusing a non-owned fixture"); return }
        let token = try String(contentsOf: root.appendingPathComponent(".local/state/ebb/ui-token"), encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
        let client = try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:\(port)/api/v1")), token: token)
        let status: Status = try await client.get("/status")
        guard status.sandboxed, URL(fileURLWithPath: status.defaultRoot).resolvingSymlinksInPath() == root, status.last == nil, !status.scan.running else { XCTFail("Refusing live/scanned helper"); return }
        let health: Health = try await client.get("/health")
        XCTAssertTrue(health.capabilities?.contains("image-candidate-catalog-v1") == true)
        let selected = root.appendingPathComponent("Pictures")
        try FileManager.default.createDirectory(at: selected, withIntermediateDirectories: true)
        let first = selected.appendingPathComponent("000.png")
        let bytes = try ImageSimilarityFixture.write(ImageSimilarityFixture.image(), to: first)
        XCTAssertLessThan(bytes.count, 1 << 20)
        for index in 1..<300 { try bytes.write(to: selected.appendingPathComponent(String(format: "%03d.png", index))) }
        try Data().write(to: selected.appendingPathComponent("empty.png"))
        let id = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        _ = try await client.startImageCatalog(.init(id: id, path: selected.path))
        let ready: ImageCatalogState = try await client.get("/duplicates/images/" + id + "?wait=1", timeout: 30)
        XCTAssertEqual(ready.state, "ready")
        let summary = try XCTUnwrap(ready.summary)
        XCTAssertEqual(summary.candidates, 300); XCTAssertEqual(summary.skipped, 1)
        var candidates: [ImageCandidate] = [], skipped: [ImageCandidateSkip] = []
        for offset in stride(from: 0, to: 300, by: 128) {
            let page = try await client.imageCatalogPage(id: id, offset: offset, limit: 128)
            XCTAssertEqual(page.id, id); XCTAssertEqual(page.page.summary, summary)
            candidates += page.page.candidates; skipped += page.page.skipped
        }
        XCTAssertEqual(Set(candidates.map(\.path)).count, 300)
        XCTAssertEqual(skipped.map(\.reason), ["empty"])
        let paths = Array(candidates.prefix(3).map(\.path))
        let before = try await client.checkImageCatalog(id: id, paths: paths)
        XCTAssertEqual(before.candidates.map(\.path), paths)
        let requests = before.candidates.map { DuplicatePreviewRequest(path: $0.path, logicalBytes: $0.logicalBytes, modified: $0.modified, resultTime: summary.time, stamp: $0.stamp) }
        let report = try await ImageSimilarityAnalyzer().analyze(reference: XCTUnwrap(requests.first), candidates: Array(requests.dropFirst()))
        XCTAssertEqual(report.ranked.count, 2); XCTAssertTrue(report.skipped.isEmpty)
        XCTAssertTrue(report.ranked.allSatisfy { $0.distance < 0.0001 })
        let after = try await client.checkImageCatalog(id: id, paths: paths)
        XCTAssertEqual(after.candidates, before.candidates)
        for candidate in candidates { XCTAssertEqual(try Data(contentsOf: URL(fileURLWithPath: candidate.path)), bytes) }
        try Data("owned changed image".utf8).write(to: first, options: .atomic)
        do { _ = try await client.checkImageCatalog(id: id, paths: [first.path]); XCTFail("Changed file passed") }
        catch EbbClientError.http(let status, _, let code) { XCTAssertEqual(status, 409); XCTAssertEqual(code, "image-catalog-changed") }
        let retired = try await client.cancelImageCatalog(id: id)
        XCTAssertEqual(retired.state, "cancelled"); XCTAssertNil(retired.summary)
        do { _ = try await client.imageCatalogPage(id: id, offset: 0); XCTFail("Retired catalog still readable") }
        catch EbbClientError.http(let status, _, let code) { XCTAssertEqual(status, 410); XCTAssertEqual(code, "image-catalog-expired") }
        let final: Status = try await client.get("/status")
        XCTAssertNil(final.last); XCTAssertFalse(final.scan.running)
        print("ok    native image catalog paging, guarded Vision, changed-file rejection and retirement")
    }
}
