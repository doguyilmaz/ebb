import EbbCore
import Foundation
import XCTest
@testable import EbbDesktop

final class AppInventoryExportTests: XCTestCase {
    private func app(_ name: String) -> InstalledApp {
        InstalledApp(name: name, bundleId: "com.example.app", version: "1.2.3", path: "/Applications/Example.app", bytes: 123, alloc: 123, apple: false, rootOwned: false, executable: "Example", leftovers: [Target(path: "/Users/sample/Library/Preferences/com.example.app.plist", bytes: 456, alloc: 456)], leftoverBytes: 456)
    }

    func testJSONPreservesExactNamesAndRelatedLocationsWithScanProvenance() throws {
        let name = "=Example, \"Çalışma\"\n創作"
        let scan = Meta(id: "sample", time: "2026-11-14T00:00:00Z", root: "/Users/sample")
        let data = try AppInventoryEncoding.data(apps: [app(name)], scan: scan, format: .json, exportedAt: Date(timeIntervalSince1970: 0))
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object["formatVersion"] as? String, "1.0.0")
        XCTAssertEqual(object["scannedAt"] as? String, scan.time)
        XCTAssertEqual(object["scanRoot"] as? String, scan.root)
        let apps = try XCTUnwrap(object["apps"] as? [[String: Any]])
        XCTAssertEqual(apps.first?["name"] as? String, name)
        let related = try XCTUnwrap(apps.first?["leftovers"] as? [[String: Any]])
        XCTAssertEqual(related.first?["path"] as? String, app(name).leftovers.first?.path)
        XCTAssertNil(object["eventId"])
    }

    func testCSVQuotesBoundariesAndMarksFormulaLikeMetadataAsText() throws {
        let data = try AppInventoryEncoding.data(apps: [app("=Example, \"quoted\"\nline"), app("  ＝Example")], scan: nil, format: .csv)
        let text = try XCTUnwrap(String(data: data, encoding: .utf8))
        XCTAssertEqual(Array(data.prefix(3)), [0xef, 0xbb, 0xbf])
        XCTAssertTrue(text.hasPrefix("\"Name\","))
        XCTAssertTrue(text.contains("\"\t=Example, \"\"quoted\"\"\nline\""))
        XCTAssertTrue(text.contains("\"\t  ＝Example\""))
        XCTAssertTrue(text.contains("\"123\",\"456\""))
        XCTAssertTrue(text.hasSuffix("\r\n"))
    }

    func testWriterCreatesOnlyTheChosenLocalFile() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ebb-export-test-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("apps.json")
        try await AppInventoryExporter.shared.write(apps: [app("Example")], scan: nil, format: .json, to: file)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), ["apps.json"])
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        XCTAssertEqual((object["apps"] as? [[String: Any]])?.count, 1)
    }
}
