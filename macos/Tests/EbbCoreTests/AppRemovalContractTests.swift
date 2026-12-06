import Foundation
import XCTest
@testable import EbbCore

final class AppRemovalContractTests: XCTestCase {
    func testExplicitEmptyAppSelectionIsNotEncodedAsFullUninstall() throws {
        let request = PlanRequest(app: "/Applications/Example.app", appPaths: [], source: "native-apps")
        let encoded = try JSONEncoder().encode(request)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        XCTAssertEqual(object["app"] as? String, "/Applications/Example.app")
        XCTAssertEqual(object["appPaths"] as? [String], [])
        let legacy = try JSONSerialization.jsonObject(with: JSONEncoder().encode(PlanRequest(app: "com.example.app"))) as? [String: Any]
        XCTAssertNil(legacy?["appPaths"])
        XCTAssertEqual(try JSONDecoder().decode(PlanRequest.self, from: encoded), request)
    }
    func testOlderEngineKeepsPrivilegedBundlesConservativeAndPathsRemainDistinct() throws {
        let old = #"{"name":"App","bundleId":"com.example.app","path":"/Applications/App.app","bytes":0,"alloc":0,"apple":false,"rootOwned":true,"executable":"App","leftovers":[],"leftoverBytes":0}"#
        let app = try JSONDecoder().decode(InstalledApp.self, from: Data(old.utf8))
        XCTAssertTrue(app.requiresAuthorization)
        XCTAssertEqual(app.id, app.path)
        let updated = old.dropLast() + ",\"requiresAuthorization\":false}"
        let current = try JSONDecoder().decode(InstalledApp.self, from: Data(updated.utf8))
        XCTAssertFalse(current.requiresAuthorization)
    }

}
