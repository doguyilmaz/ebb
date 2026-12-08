import EbbCore
import Foundation
import XCTest
@testable import EbbDesktop

final class PathDetailTargetTests: XCTestCase {
    func testKnownFilesUseCompactLayoutButFoldersAndUnknownPathsKeepAnalysisRoom() throws {
        for kind in ["file", "link", "dir", "other", "future-kind"] {
            let item = FileItem(path: "/scan/entry", name: "entry", kind: kind, alloc: 1, bytes: 1, files: 1, modified: 0)
            let target = PathDetailTarget(item: item)
            XCTAssertEqual(target.path, item.path)
            XCTAssertEqual(target.layout, kind == "file" || kind == "link" ? .file : .standard)
        }
        XCTAssertEqual(PathDetailTarget(path: "/unknown").layout, .standard)
    }

    func testMapTargetsResolveOnlyRealNodesWithinTheRenderedTree() throws {
        let json = #"{"id":1,"name":"scan","kind":0,"alloc":10,"unique":10,"files":3,"children":[{"id":2,"name":"Folder","kind":0,"alloc":10,"unique":10,"files":2,"children":[{"id":3,"name":"Café.png","kind":1,"alloc":5,"unique":5,"files":1},{"id":4,"name":"Shortcut","kind":2,"alloc":1,"unique":1,"files":1}]},{"id":5,"name":"Other files","kind":3,"alloc":4,"unique":4,"files":1,"other":1}]}"#
        let root = try JSONDecoder().decode(DiskNode.self, from: Data(json.utf8))
        for base in ["/scan", "/scan/", "/"] {
            let prefix = base.hasSuffix("/") ? base : base + "/"
            for leaf in ["Folder/Café.png", "Folder/Shortcut"] {
                XCTAssertEqual(PathDetailTarget(path: prefix + leaf, root: root, base: base).layout, .file)
            }
            for path in [base, prefix + "Folder", prefix + "Missing", prefix + "Other files", prefix + "Folder/../Café.png", prefix + "Folder//Café.png"] {
                XCTAssertEqual(PathDetailTarget(path: path, root: root, base: base).layout, .standard, path)
            }
        }
        XCTAssertEqual(PathDetailTarget(path: "/scanned/Folder/Café.png", root: root, base: "/scan").layout, .standard)
    }

    @MainActor func testResetClosesTheCapturedTarget() {
        let state = ExploreState()
        state.detailTarget = PathDetailTarget(path: "/scan/file", layout: .file)
        state.reset()
        XCTAssertNil(state.detailTarget)
    }
}
