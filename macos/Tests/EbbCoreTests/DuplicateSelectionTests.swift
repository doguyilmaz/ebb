import EbbCore
import XCTest

final class DuplicateSelectionTests: XCTestCase {
    func testPreferredCopyNeverEntersCleanupPaths() {
        let group = DuplicateGroup(size: 42, copies: [.init(path: "/dummy/copy"), .init(path: "/dummy/original"), .init(path: "/dummy/third")])
        XCTAssertEqual(group.extraPaths(keeping: "/dummy/original"), ["/dummy/copy", "/dummy/third"])
        XCTAssertEqual(group.extraPaths(), ["/dummy/original", "/dummy/third"])
    }

    func testInvalidPreferenceStillKeepsOneCopyAndEmptyGroupStaysEmpty() {
        let group = DuplicateGroup(size: 42, copies: [.init(path: "/dummy/a"), .init(path: "/dummy/b")])
        XCTAssertEqual(group.extraPaths(keeping: "/not/in/group"), ["/dummy/b"])
        XCTAssertTrue(DuplicateGroup(size: 0).extraPaths().isEmpty)
        XCTAssertTrue(DuplicateGroup(size: 42, copies: [.init(path: "/dummy/only")]).extraPaths().isEmpty)
    }
}
