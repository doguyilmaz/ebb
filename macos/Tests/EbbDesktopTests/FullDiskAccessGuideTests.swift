import EbbCore
import XCTest
@testable import EbbDesktop

final class FullDiskAccessGuideTests: XCTestCase {
    func testPermissionGuidanceNamesTheActualEngineOwner() {
        let app = FullDiskAccessGuide(access: Access(kind: "app", path: "/Applications/ebb Refined.app"))
        XCTAssertEqual(app.target, "ebb Refined")
        XCTAssertEqual(app.path, "/Applications/ebb Refined.app")
        XCTAssertTrue(app.instruction.contains("Add ebb Refined"))
        let terminal = FullDiskAccessGuide(access: Access(kind: "terminal", name: " iTerm "))
        XCTAssertEqual(terminal.target, "iTerm")
        XCTAssertNil(terminal.path)
        XCTAssertFalse(terminal.instruction.contains("Add ebb"))
        let binary = FullDiskAccessGuide(access: Access(kind: "binary", path: "/opt/homebrew/bin/ebb"))
        XCTAssertEqual(binary.path, "/opt/homebrew/bin/ebb")
        XCTAssertTrue(binary.target.contains("command"))
        let unknown = FullDiskAccessGuide(access: Access(kind: "app", path: "https://example.com"))
        XCTAssertNil(unknown.path)
        XCTAssertEqual(unknown.target, "The app that started ebb")
    }
}
