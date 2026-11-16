import XCTest
@testable import EbbDesktop

@MainActor final class FolderBreadcrumbTests: XCTestCase {
    func testEveryAncestorRemainsAvailableBeyondTheVisibleTail() {
        let trail = FolderBreadcrumb.trail(path: "/Scan/Projects/Client/Archive/2026/Print/Final", root: "/Scan")
        XCTAssertEqual(trail.map(\.path), ["/Scan", "/Scan/Projects", "/Scan/Projects/Client", "/Scan/Projects/Client/Archive", "/Scan/Projects/Client/Archive/2026", "/Scan/Projects/Client/Archive/2026/Print", "/Scan/Projects/Client/Archive/2026/Print/Final"])
        XCTAssertEqual(trail.dropFirst().dropLast(3).map(\.name), ["Projects", "Client", "Archive"])
        XCTAssertEqual(trail.suffix(3).map(\.name), ["2026", "Print", "Final"])
    }
    func testRootSlashesUnicodeAndLiteralURLCharacters() {
        XCTAssertEqual(FolderBreadcrumb.trail(path: "/", root: "/").map(\.path), ["/"])
        XCTAssertEqual(FolderBreadcrumb.trail(path: "/Users/東京/Work #1 %", root: "/").map(\.path), ["/", "/Users", "/Users/東京", "/Users/東京/Work #1 %"])
        XCTAssertEqual(FolderBreadcrumb.trail(path: "/Scan/Work", root: "/Scan/").map(\.path), ["/Scan", "/Scan/Work"])
    }
    func testRelativeSiblingPrefixAndEscapingPathsProduceNoNavigationTargets() {
        for path in ["relative/path", "/Scan-other/Work", "/Scan/../Outside"] {
            XCTAssertTrue(FolderBreadcrumb.trail(path: path, root: "/Scan").isEmpty)
        }
        XCTAssertTrue(FolderBreadcrumb.trail(path: "/Scan/Work", root: "Scan").isEmpty)
    }
}
