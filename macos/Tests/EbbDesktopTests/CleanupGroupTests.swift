import EbbCore
import XCTest
@testable import EbbDesktop

final class CleanupGroupTests: XCTestCase {
    private func finding(_ id: String, bytes: UInt64 = 100, ignored: Bool = false, manual: Bool = false) -> FindingView {
        FindingView(id: id, ruleId: id, title: id, category: "app-cache", safety: "regenerable", bytes: bytes, alloc: bytes, why: "Fixture", impact: "Fixture", actions: [FindingAction(kind: manual ? "manual" : "delete")], ignored: ignored)
    }

    func testGroupSelectionNeverAddsIgnoredOrManualItemsAndPreservesOtherGroups() {
        let group = CleanupGroup(category: "app-cache", findings: [finding("first"), finding("second"), finding("ignored", ignored: true), finding("manual", manual: true)])
        var selected: Set<String> = ["unrelated", "first"]
        XCTAssertEqual(group.selection(in: selected), .partial)
        group.toggle(in: &selected)
        XCTAssertEqual(selected, ["unrelated", "first", "second"])
        XCTAssertEqual(group.selection(in: selected), .all)
        group.toggle(in: &selected)
        XCTAssertEqual(selected, ["unrelated"])
        XCTAssertEqual(group.selection(in: selected), .none)
    }

    func testOversizedRecordedAndReviewTotalsSaturate() throws {
        let findings = [finding("huge", bytes: .max - 1), finding("another", bytes: 2)]
        let group = try XCTUnwrap(CleanupGroup.grouped(findings).first)
        XCTAssertEqual(group.bytes, .max)
        XCTAssertEqual(CleanupOutlineNode(group: group).reviewBytes, .max)
    }

    func testNonActionableGroupDoesNotChangeSelection() {
        let group = CleanupGroup(category: "app-cache", findings: [finding("manual", manual: true), finding("ignored", ignored: true)])
        var selected: Set<String> = ["unrelated"]
        group.toggle(in: &selected)
        XCTAssertTrue(group.eligibleIDs.isEmpty)
        XCTAssertEqual(selected, ["unrelated"])
    }

    func testGroupingRetainsEveryFindingAndSortsByBytes() {
        let first = finding("small", bytes: 1)
        let second = FindingView(id: "large", ruleId: "large", title: "large", category: "installer", safety: "caution", bytes: 500, alloc: 500, why: "Fixture", impact: "Fixture")
        let groups = CleanupGroup.grouped([first, second, finding("other", bytes: 2)])
        XCTAssertEqual(groups.map(\.category), ["installer", "app-cache"])
        XCTAssertEqual(groups.map(\.bytes), [500, 3])
        XCTAssertEqual(Set(groups.flatMap(\.findings).map(\.id)), ["small", "large", "other"])
    }
}
