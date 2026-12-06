import EbbCore
import XCTest
@testable import EbbDesktop

@MainActor
final class DuplicateComparisonIndexTests: XCTestCase {
    func testReturningToAWideMatchReusesItsFolderIndexOnlyWithinTheResultAndSizeLimit() {
        let choices = DuplicateChoices()
        func group(_ name: String, _ count: Int) -> DuplicateGroup {
            DuplicateGroup(size: 1, copies: (0..<count).map {
                DuplicateCopy(path: "/scan/\(name)/Folder \($0)/Item", bytes: 1)
            })
        }
        let a = group("A", 256), b = group("B", 128), narrow = group("two", 2)
        weak var first: DuplicateComparisonIndex?
        first = choices.comparisonIndex(for: a)
        XCTAssertEqual(first?.folderCaption(for: a.copies[100].path)?.title, "Folder 100")
        _ = choices.comparisonIndex(for: narrow)
        XCTAssertNotNil(first)
        XCTAssertTrue(first === choices.comparisonIndex(for: a))
        weak var next: DuplicateComparisonIndex?
        next = choices.comparisonIndex(for: b)
        XCTAssertNil(first)
        choices.resetResultChoices()
        XCTAssertNil(next)
        let huge = group("huge", 16_385)
        weak var oversized: DuplicateComparisonIndex?
        oversized = choices.comparisonIndex(for: huge)
        _ = choices.comparisonIndex(for: narrow)
        XCTAssertNil(oversized)
    }

    func testWideSavingsHandleMissingPathsKeptExclusionsAndAnUnrepresentableCombinedSize() {
        let copies = (0..<96).map { DuplicateCopy(path: "/scan/Copy-\($0)", bytes: UInt64($0)) }
        let group = DuplicateGroup(size: 100, copies: copies)
        let index = DuplicateComparisonIndex(group)
        for keeper in [copies[45].path, "/missing", nil] {
            let left: Set<String> = [copies[45].path, copies[90].path, "/missing"]
            XCTAssertEqual(index.recoverableBytes(keeping: keeper, leaving: left), group.extraBytes(keeping: keeper, leaving: left))
        }
        let largeCopies = [DuplicateCopy(path: "/scan/First", bytes: .max)] + Array(copies.dropFirst())
        let largeGroup = DuplicateGroup(size: .max, copies: largeCopies)
        let largeIndex = DuplicateComparisonIndex(largeGroup)
        let kept = largeCopies[0].path
        XCTAssertEqual(largeIndex.recoverableBytes(keeping: kept, leaving: []), largeGroup.extraBytes(keeping: kept))
        XCTAssertEqual(largeIndex.recoverableBytes(keeping: kept, leaving: [copies[95].path]),
                       largeGroup.extraBytes(keeping: kept, leaving: [copies[95].path]))
    }
}
