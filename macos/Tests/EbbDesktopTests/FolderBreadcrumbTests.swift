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

    func testCanonicalServicePathsKeepTheirExactSpelling() throws {
        let root = "/private/tmp/ebb-breadcrumb-" + UUID().uuidString
        let paths = [root, root + "/Originals", root + "/Originals/東京 #1 %"]
        try FileManager.default.createDirectory(atPath: paths.last!, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: root) }
        XCTAssertEqual(FolderBreadcrumb.trail(path: paths.last!, root: root).map(\.path), paths)
        XCTAssertEqual(FolderBreadcrumb.parent(path: paths.last!, root: root), paths[1])
        XCTAssertEqual(FolderBreadcrumb.parent(path: paths[1], root: root), root)
        XCTAssertNil(FolderBreadcrumb.parent(path: root, root: root))
        XCTAssertNil(FolderBreadcrumb.parent(path: root + "-neighbor/Originals", root: root))
        XCTAssertEqual(FolderBreadcrumb.trail(path: root, root: root).map(\.path), [root])
        XCTAssertTrue(FolderBreadcrumb.trail(path: root + "/Originals", root: String(root.dropFirst("/private".count))).isEmpty,
            "The client must not invent filesystem alias equivalence for service navigation")
    }

    func testLexicalCleanupDoesNotResolveLocalFilesystemAliases() {
        XCTAssertEqual(FolderBreadcrumb.trail(path: "/private/tmp/Scan//Work/./Draft/../Final/", root: "/private/tmp/Scan/").map(\.path),
            ["/private/tmp/Scan", "/private/tmp/Scan/Work", "/private/tmp/Scan/Work/Final"])
        XCTAssertTrue(FolderBreadcrumb.trail(path: "/Scan/../../Scan", root: "/Scan").isEmpty)
    }

    func testBranchIdentifiesOnlyTheDirectFolderInsideTheRecordedAncestor() {
        XCTAssertEqual(FolderBreadcrumb.branch(containing: "/Scan/München — 東京/Final/2026", under: "/Scan/"), "/Scan/München — 東京")
        XCTAssertEqual(FolderBreadcrumb.branch(containing: "/Users/東京/Final #1", under: "/"), "/Users")
        XCTAssertEqual(FolderBreadcrumb.branch(containing: "/Scan/Work/Drafts/../Final/", under: "/Scan/Work"), "/Scan/Work/Final")
        XCTAssertNil(FolderBreadcrumb.branch(containing: "/Scan/Work", under: "/Scan/Work"))
        XCTAssertNil(FolderBreadcrumb.branch(containing: "/Scan/Work-backup/Final", under: "/Scan/Work"))
        XCTAssertNil(FolderBreadcrumb.branch(containing: "/private/tmp/Scan/Work", under: "/tmp/Scan"))
    }
}
