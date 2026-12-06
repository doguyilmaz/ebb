import Foundation
import XCTest
@testable import EbbCore

final class ApplicationRevisionTests: XCTestCase {
    private let legacy = Data(#"{"name":"Studio","bundleId":"org.example.Studio","version":"1.0.0","path":"/owned/Studio.app","apple":false,"rootOwned":false,"requiresAuthorization":false}"#.utf8)
    func testLegacyMetadataAndBoundedRevisionRoundTrip() throws {
        let old = try JSONDecoder().decode(ApplicationMetadata.self, from: legacy)
        XCTAssertNil(old.metadataRevision)
        let revision = String(repeating: "a", count: 64)
        let current = ApplicationMetadata(name: old.name, bundleId: old.bundleId, version: old.version, path: old.path, metadataRevision: revision)
        let catalogue = ApplicationCatalogue(apps: [current], complete: true, revision: revision)
        let report = ApplicationInspectionReport(application: current, locations: [], complete: true, catalogueRevision: revision)
        XCTAssertEqual(try JSONDecoder().decode(ApplicationCatalogue.self, from: JSONEncoder().encode(catalogue)), catalogue)
        XCTAssertEqual(try JSONDecoder().decode(ApplicationInspectionReport.self, from: JSONEncoder().encode(report)), report)
        XCTAssertNotEqual(old, current, "Same-name/version observations still differ when the native identity changes")
    }
    func testMalformedOrOverBudgetRevisionsNeverReachTheImageCache() throws {
        for invalid in [String(repeating: "x", count: 129), "two tokens", "bad\u{0}token", "東京"] {
            var metadata = try XCTUnwrap(JSONSerialization.jsonObject(with: legacy) as? [String: Any])
            metadata["metadataRevision"] = invalid
            XCTAssertThrowsError(try JSONDecoder().decode(ApplicationMetadata.self, from: JSONSerialization.data(withJSONObject: metadata)))
            let app = ApplicationMetadata(name: "Studio", bundleId: "org.example.Studio", path: "/owned/Studio.app")
            XCTAssertThrowsError(try JSONDecoder().decode(ApplicationCatalogue.self, from: JSONEncoder().encode(ApplicationCatalogue(apps: [app], complete: true, revision: invalid))))
            XCTAssertThrowsError(try JSONDecoder().decode(ApplicationInspectionReport.self, from: JSONEncoder().encode(ApplicationInspectionReport(application: app, locations: [], complete: true, catalogueRevision: invalid))))
        }
    }
}
