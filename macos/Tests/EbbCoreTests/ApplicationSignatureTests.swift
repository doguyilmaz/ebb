import Foundation
import XCTest
@testable import EbbCore

final class ApplicationSignatureTests: XCTestCase {
    func testNativeBooleanShapeAndDeclaredGroupEvidenceDecodeWithoutBecomingRemovalAuthority() throws {
        let data = Data(#"{"state":"recorded","adHoc":true,"metadataChecked":true,"identifier":"org.example.Owned","groups":["group.org.example.suite"],"complete":true}"#.utf8)
        let signature = try JSONDecoder().decode(ApplicationSignature.self, from: data)
        XCTAssertTrue(signature.adHoc && signature.metadataChecked && signature.complete)
        XCTAssertEqual(signature.groups, ["group.org.example.suite"])
        let location = ApplicationInspectionLocation(path: "/Users/sample/Library/Group Containers/group.org.example.suite", relation: "entitlement", shared: true, role: "data", state: "kept")
        XCTAssertFalse(location.canSelectForRemoval)
        let app = ApplicationMetadata(name: "Owned", bundleId: "org.example.Owned", path: "/Applications/Owned.app")
        let report = ApplicationInspectionReport(application: app, locations: [location], complete: true, signature: signature)
        XCTAssertEqual(try JSONDecoder().decode(ApplicationInspectionReport.self, from: JSONEncoder().encode(report)), report)
    }
    func testSignatureFieldIsOptionalForPreviouslyPreparedHelpers() throws {
        let data = Data(#"{"application":{"name":"Owned","bundleId":"org.example.Owned","path":"/Applications/Owned.app","apple":false,"rootOwned":false,"requiresAuthorization":false},"locations":[],"complete":true}"#.utf8)
        let report = try JSONDecoder().decode(ApplicationInspectionReport.self, from: data)
        XCTAssertNil(report.signature)
        XCTAssertTrue(report.locations.isEmpty)
    }
    func testUnsupportedMetadataCannotCreateAnUnboundedDetailsPopover() throws {
        for signature in [ApplicationSignature(state: "recorded", groups: Array(repeating: "group.org.example.suite", count: 65)), ApplicationSignature(state: "recorded", signer: String(repeating: "a", count: 4097)), ApplicationSignature(state: "recorded", groups: [String(repeating: "a", count: 256)])] {
            XCTAssertThrowsError(try JSONDecoder().decode(ApplicationSignature.self, from: JSONEncoder().encode(signature)))
        }
    }
}
