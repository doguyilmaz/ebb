import EbbCore
import XCTest
@testable import EbbDesktop

@MainActor
final class DuplicateComparisonIndexTests: XCTestCase {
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
