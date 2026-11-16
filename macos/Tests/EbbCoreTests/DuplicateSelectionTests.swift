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

    func testExtraBytesFollowTheChosenCopyInsteadOfTheOriginalEstimate() {
        let group = DuplicateGroup(size: 100, copies: [.init(path: "/dummy/a", bytes: 10), .init(path: "/dummy/b", bytes: 20), .init(path: "/dummy/c", bytes: 40)], wasted: 60)
        XCTAssertEqual(group.extraBytes(), 60)
        XCTAssertEqual(group.extraBytes(keeping: "/dummy/c"), 30)
        XCTAssertEqual(group.extraBytes(keeping: "/missing"), 60)
        XCTAssertEqual(group.extraPaths(keeping: "/dummy/c"), ["/dummy/a", "/dummy/b"])
        XCTAssertEqual(DuplicateGroup(size: 0).extraBytes(), 0)
    }

    func testSavedResultDecodesOlderAndRecordedSearchThresholds() throws {
        let old = Data(#"{"root":"/dummy","time":"2026-11-14T01:00:00Z","groups":[],"wasted":0,"hashed":0,"elapsed":0}"#.utf8)
        let legacy = try JSONDecoder().decode(DuplicateResult.self, from: old)
        XCTAssertNil(legacy.minSize)
        XCTAssertNil(legacy.verification)
        let recent = DuplicateResult(root: legacy.root, time: legacy.time, minSize: 10_000_000)
        let roundtrip = try JSONDecoder().decode(DuplicateResult.self, from: JSONEncoder().encode(recent))
        XCTAssertEqual(roundtrip.minSize, 10_000_000)
    }

    func testRemovedKeepPreferenceResolvesToAVisibleSafeCopy() {
        let old = DuplicateGroup(size: 100, copies: [.init(path: "/dummy/a"), .init(path: "/dummy/b")])
        let preferred = old.copyToKeep(preferred: "/dummy/b")?.path
        let refreshed = DuplicateGroup(size: 100, copies: [.init(path: "/dummy/a", bytes: 10), .init(path: "/dummy/c", bytes: 30)])
        XCTAssertEqual(refreshed.id, old.id)
        XCTAssertEqual(refreshed.copyToKeep(preferred: preferred)?.path, "/dummy/a")
        XCTAssertEqual(refreshed.extraPaths(keeping: preferred), ["/dummy/c"])
        XCTAssertEqual(refreshed.extraBytes(keeping: preferred), 30)
    }

    func testRemovalRequestPinsThePresentedSearchAndOnlySendsKeptFiles() throws {
        let group = DuplicateGroup(size: 100, copies: [.init(path: "/dummy/a"), .init(path: "/dummy/b")])
        let result = DuplicateResult(root: "/dummy", time: "2026-11-14T03:00:00Z", groups: [group], verification: "stable-files-v1")
        let selection = result.removalSelection(keeping: [group.id: "/dummy/b"])
        let request = PlanRequest(source: "ui", duplicates: selection)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(request)) as? [String: Any])
        XCTAssertNil(object["paths"])
        let duplicate = try XCTUnwrap(object["duplicates"] as? [String: Any])
        XCTAssertEqual(duplicate["resultTime"] as? String, result.time)
        XCTAssertEqual(duplicate["keepPaths"] as? [String], ["/dummy/b"])
        XCTAssertEqual(result.removalSelection(keeping: [group.id: "/missing"]).keepPaths, ["/dummy/a"])
        let restored = try JSONDecoder().decode(DuplicateResult.self, from: JSONEncoder().encode(result))
        XCTAssertEqual(restored.verification, "stable-files-v1")
    }

    func testScopedReviewIncludesOnlyCurrentResultGroupsAndNeverFallsBackToAll() {
        let first = DuplicateGroup(size: 100, copies: [.init(path: "/scan/a.pdf"), .init(path: "/scan/b.pdf")])
        let hidden = DuplicateGroup(size: 200, copies: [.init(path: "/scan/a.png"), .init(path: "/scan/b.png")])
        let result = DuplicateResult(root: "/scan", time: "shown", groups: [first, hidden])
        let selected = result.removalSelection(keeping: [first.id: "/scan/b.pdf", hidden.id: "/scan/b.png"], including: [first.id])
        XCTAssertEqual(selected.resultTime, "shown")
        XCTAssertEqual(selected.keepPaths, ["/scan/b.pdf"])
        XCTAssertTrue(result.removalSelection(including: []).keepPaths.isEmpty)
        XCTAssertTrue(result.removalSelection(including: ["retired-group"]).keepPaths.isEmpty)
        XCTAssertEqual(result.removalSelection().keepPaths, ["/scan/a.pdf", "/scan/a.png"])
    }
}
