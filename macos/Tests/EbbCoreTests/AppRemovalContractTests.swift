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
}
